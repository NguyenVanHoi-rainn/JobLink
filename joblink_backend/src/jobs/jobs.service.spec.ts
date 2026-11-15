import { BadRequestException } from '@nestjs/common';
import { Test, TestingModule } from '@nestjs/testing';
import { PrismaService } from '../prisma/prisma.service.js';
import { JobsService } from './jobs.service.js';

describe('JobsService paid active slots', () => {
  let service: JobsService;
  let moduleRef: TestingModule;
  let prisma: {
    employerProfile: { findUnique: jest.Mock };
    $transaction: jest.Mock;
  };
  let tx: {
    job: {
      findFirst: jest.Mock;
      count: jest.Mock;
      update: jest.Mock;
    };
    employerEntitlement: { aggregate: jest.Mock };
  };

  beforeEach(async () => {
    tx = {
      job: {
        findFirst: jest.fn().mockResolvedValue({
          id: 'job-1',
          employerId: 'employer-1',
          status: 'DRAFT',
          deadline: null,
        }),
        count: jest.fn(),
        update: jest.fn().mockResolvedValue({ id: 'job-1', status: 'PUBLISHED' }),
      },
      employerEntitlement: {
        aggregate: jest.fn().mockResolvedValue({
          _sum: { grantedQuantity: null },
        }),
      },
    };
    prisma = {
      employerProfile: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'employer-1',
          employerType: 'COMPANY',
          verificationStatus: 'VERIFIED',
          phoneVerifiedAt: null,
          identityVerifiedAt: null,
          taxVerifiedAt: null,
        }),
      },
      $transaction: jest.fn((callback: (transaction: typeof tx) => unknown) =>
        callback(tx),
      ),
    };
    moduleRef = await Test.createTestingModule({
      providers: [
        JobsService,
        { provide: PrismaService, useValue: prisma },
      ],
    }).compile();
    service = moduleRef.get(JobsService);
  });

  afterEach(async () => {
    await moduleRef.close();
  });

  it('preserves the current verification-based limit when no paid slots exist', async () => {
    tx.job.count.mockResolvedValue(10);

    await expect(service.publishJob('user-1', 'job-1')).rejects.toBeInstanceOf(
      BadRequestException,
    );
    expect(tx.job.update).not.toHaveBeenCalled();
  });

  it('allows the configured number of additional active job slots', async () => {
    tx.job.count.mockResolvedValue(10);
    tx.employerEntitlement.aggregate.mockResolvedValue({
      _sum: { grantedQuantity: 2 },
    });

    await expect(service.publishJob('user-1', 'job-1')).resolves.toMatchObject({
      status: 'PUBLISHED',
    });
    expect(tx.job.update).toHaveBeenCalledTimes(1);
  });
});
