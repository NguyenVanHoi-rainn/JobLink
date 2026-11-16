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

describe('JobsService job requirements', () => {
  const existingJob = {
    id: 'job-1',
    employerId: 'employer-1',
    status: 'DRAFT',
    latitude: null,
    longitude: null,
    startTime: new Date('1970-01-01T08:00:00.000Z'),
    endTime: new Date('1970-01-01T17:00:00.000Z'),
    workDays: ['MONDAY'],
    urgent: false,
    urgentUntil: null,
    deadline: null,
  };
  let service: JobsService;
  let prisma: {
    employerProfile: { findUnique: jest.Mock };
    category: { findFirst: jest.Mock };
    job: { findFirst: jest.Mock };
    $transaction: jest.Mock;
  };
  let tx: {
    job: {
      create: jest.Mock;
      update: jest.Mock;
      findUnique: jest.Mock;
    };
  };

  beforeEach(() => {
    tx = {
      job: {
        create: jest.fn().mockResolvedValue({ id: 'job-1' }),
        update: jest.fn(),
        findUnique: jest.fn().mockResolvedValue({
          id: 'job-1',
          requirements: 'Experience required',
        }),
      },
    };
    prisma = {
      employerProfile: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'employer-1',
        }),
      },
      category: {
        findFirst: jest.fn().mockResolvedValue({ id: 'category-1' }),
      },
      job: {
        findFirst: jest.fn().mockResolvedValue(existingJob),
      },
      $transaction: jest.fn((callback: (transaction: typeof tx) => unknown) =>
        callback(tx),
      ),
    };
    service = new JobsService(prisma as unknown as PrismaService);
  });

  it('stores requirements when creating a job', async () => {
    await service.createJob('user-1', {
      title: 'Cashier',
      description: 'Serve customers',
      requirements: '  Customer service experience  ',
      categoryId: 'category-1',
      salary: 30000,
      salaryType: 'HOURLY',
      location: 'District 1',
      shiftType: 'MORNING',
      startTime: '08:00',
      endTime: '17:00',
      workDays: ['MONDAY'],
    });

    expect(tx.job.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          requirements: 'Customer service experience',
        }),
      }),
    );
  });

  it('updates and clears requirements', async () => {
    await service.updateJob('user-1', 'job-1', {
      requirements: '  Customer service experience  ',
    });
    expect(tx.job.update).toHaveBeenLastCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          requirements: 'Customer service experience',
        }),
      }),
    );

    await service.updateJob('user-1', 'job-1', { requirements: '  ' });
    expect(tx.job.update).toHaveBeenLastCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({ requirements: null }),
      }),
    );
  });
});
