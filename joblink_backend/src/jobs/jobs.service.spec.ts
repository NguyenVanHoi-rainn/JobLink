import { BadRequestException } from '@nestjs/common';
import { Test, TestingModule } from '@nestjs/testing';
import { PrismaService } from '../prisma/prisma.service.js';
import { JobsService } from './jobs.service.js';
import { UpdateJobDto } from './dto/update-job.dto.js';

describe('JobsService verification-based active job slots', () => {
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
  };

  beforeEach(async () => {
    tx = {
      job: {
        findFirst: jest.fn().mockResolvedValue({
          id: 'job-1',
          employerId: 'employer-1',
          status: 'DRAFT',
          title: 'Cashier',
          description: 'Serve customers',
          requirements: null,
          benefits: null,
          headcount: 2,
          acceptedCount: 0,
          deadline: null,
        }),
        count: jest.fn(),
        update: jest
          .fn()
          .mockResolvedValue({ id: 'job-1', status: 'PUBLISHED' }),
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
      providers: [JobsService, { provide: PrismaService, useValue: prisma }],
    }).compile();
    service = moduleRef.get(JobsService);
  });

  afterEach(async () => {
    await moduleRef.close();
  });

  it('blocks publishing when verified company reaches 10 active jobs', async () => {
    tx.job.count.mockResolvedValue(10);

    await expect(service.publishJob('user-1', 'job-1')).rejects.toBeInstanceOf(
      BadRequestException,
    );
    expect(tx.job.update).not.toHaveBeenCalled();
  });

  it('allows publishing when below the verification-based active job limit', async () => {
    tx.job.count.mockResolvedValue(9);

    await expect(service.publishJob('user-1', 'job-1')).resolves.toMatchObject({
      status: 'PUBLISHED',
    });
    expect(tx.job.update).toHaveBeenCalledTimes(1);
  });

  it('blocks republishing when acceptedCount has reached headcount', async () => {
    tx.job.findFirst.mockResolvedValue({
      id: 'job-1',
      employerId: 'employer-1',
      status: 'CLOSED',
      title: 'Cashier',
      description: 'Serve customers',
      requirements: null,
      benefits: null,
      headcount: 2,
      acceptedCount: 2,
      deadline: null,
    });

    await expect(
      service.republishJob('user-1', 'job-1'),
    ).rejects.toBeInstanceOf(BadRequestException);
    expect(tx.job.update).not.toHaveBeenCalled();
  });

  it('converts Prisma P2034 serialization conflict into BadRequestException', async () => {
    prisma.$transaction.mockRejectedValueOnce({ code: 'P2034' });

    await expect(service.publishJob('user-1', 'job-1')).rejects.toBeInstanceOf(
      BadRequestException,
    );
  });
});

describe('JobsService job requirements and safety fixes', () => {
  const existingJob = {
    id: 'job-1',
    employerId: 'employer-1',
    categoryId: 'category-1',
    title: 'Cashier',
    description: 'Serve customers',
    requirements: null,
    benefits: null,
    salary: 30000,
    salaryType: 'HOURLY',
    location: 'District 1',
    latitude: null,
    longitude: null,
    startTime: new Date('1970-01-01T08:00:00.000Z'),
    endTime: new Date('1970-01-01T17:00:00.000Z'),
    workDays: ['MONDAY'],
    deadline: null,
    status: 'DRAFT',
    headcount: 2,
    acceptedCount: 0,
    autoCloseWhenFull: true,
  };

  let service: JobsService;
  let prisma: {
    employerProfile: { findUnique: jest.Mock };
    category: { findFirst: jest.Mock };
    job: { findFirst: jest.Mock; findUnique: jest.Mock };
    report: { findFirst: jest.Mock };
    $transaction: jest.Mock;
  };
  let tx: {
    job: {
      create: jest.Mock;
      findFirst: jest.Mock;
      update: jest.Mock;
      updateMany: jest.Mock;
      findUnique: jest.Mock;
    };
    jobBranch: {
      createMany: jest.Mock;
      deleteMany: jest.Mock;
      findMany: jest.Mock;
    };
    jobShift: {
      createMany: jest.Mock;
      deleteMany: jest.Mock;
      findMany: jest.Mock;
    };
    jobSkill: {
      findMany: jest.Mock;
      deleteMany: jest.Mock;
      createMany: jest.Mock;
    };
    skill: {
      findFirst: jest.Mock;
      create: jest.Mock;
    };
    application: {
      count: jest.Mock;
      findMany: jest.Mock;
      updateMany: jest.Mock;
    };
    notification: {
      createMany: jest.Mock;
    };
    report: {
      create: jest.Mock;
      count: jest.Mock;
    };
  };

  beforeEach(() => {
    tx = {
      job: {
        create: jest.fn().mockResolvedValue({ id: 'job-1' }),
        findFirst: jest.fn().mockResolvedValue(existingJob),
        update: jest
          .fn()
          .mockImplementation((args: { data: Record<string, unknown> }) =>
            Promise.resolve({ ...existingJob, ...args.data }),
          ),
        updateMany: jest.fn().mockResolvedValue({ count: 1 }),
        findUnique: jest.fn().mockResolvedValue({
          id: 'job-1',
          requirements: 'Experience required',
        }),
      },
      jobBranch: {
        createMany: jest.fn().mockResolvedValue({ count: 0 }),
        deleteMany: jest.fn().mockResolvedValue({ count: 0 }),
        findMany: jest.fn().mockResolvedValue([]),
      },
      jobShift: {
        createMany: jest.fn().mockResolvedValue({ count: 1 }),
        deleteMany: jest.fn().mockResolvedValue({ count: 0 }),
        findMany: jest.fn().mockResolvedValue([]),
      },
      jobSkill: {
        findMany: jest.fn().mockResolvedValue([]),
        deleteMany: jest.fn().mockResolvedValue({ count: 0 }),
        createMany: jest.fn().mockResolvedValue({ count: 0 }),
      },
      skill: {
        findFirst: jest.fn().mockResolvedValue(null),
        create: jest
          .fn()
          .mockImplementation((args: { data: { name: string } }) =>
            Promise.resolve({ id: 'skill-new-1', name: args.data.name }),
          ),
      },
      application: {
        count: jest.fn().mockResolvedValue(0),
        findMany: jest.fn().mockResolvedValue([]),
        updateMany: jest.fn().mockResolvedValue({ count: 0 }),
      },
      notification: {
        createMany: jest.fn().mockResolvedValue({ count: 0 }),
      },
      report: {
        create: jest.fn().mockResolvedValue({ id: 'report-3' }),
        count: jest.fn().mockResolvedValue(0),
      },
    };
    prisma = {
      employerProfile: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'employer-1',
          companyName: 'Test Shop',
          contactName: 'Owner',
          phone: '0900000000',
        }),
      },
      category: {
        findFirst: jest.fn().mockResolvedValue({ id: 'category-1' }),
      },
      job: {
        findFirst: jest.fn().mockResolvedValue(existingJob),
        findUnique: jest.fn().mockResolvedValue({
          id: 'job-1',
          status: 'FULL',
          employer: { userId: 'employer-u1' },
        }),
      },
      report: {
        findFirst: jest.fn().mockResolvedValue(null),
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
    expect(tx.jobShift.createMany).toHaveBeenCalledTimes(1);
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

  it('blocks reducing headcount below acceptedCount', async () => {
    const jobWithTwoAccepted = {
      ...existingJob,
      status: 'FULL',
      headcount: 2,
      acceptedCount: 2,
    };
    prisma.job.findFirst.mockResolvedValue(jobWithTwoAccepted);
    tx.job.update.mockImplementation(
      (args: { data: Record<string, unknown> }) =>
        Promise.resolve({ ...jobWithTwoAccepted, ...args.data }),
    );

    await expect(
      service.updateJob('user-1', 'job-1', { headcount: 1 }),
    ).rejects.toBeInstanceOf(BadRequestException);
  });

  it('reopens FULL job to PUBLISHED when headcount increases above acceptedCount and accepts unchanged branches without headcount', async () => {
    const fullJob = {
      ...existingJob,
      status: 'FULL',
      headcount: 1,
      acceptedCount: 1,
    };
    prisma.job.findFirst.mockResolvedValue(fullJob);
    tx.job.update.mockImplementation(
      (args: { data: Record<string, unknown> }) =>
        Promise.resolve({ ...fullJob, ...args.data }),
    );
    tx.application.count.mockResolvedValue(1);
    tx.jobBranch.findMany.mockResolvedValue([
      {
        branchName: 'CN1',
        address: 'Q1',
        latitude: 10.77,
        longitude: 106.7,
        headcount: 1,
      },
    ]);

    const dto = {
      headcount: 2,
      branches: [
        {
          branchName: 'CN1',
          address: 'Q1',
          latitude: 10.77,
          longitude: 106.7,
        },
      ],
    } as unknown as UpdateJobDto;

    await expect(
      service.updateJob('user-1', 'job-1', dto),
    ).resolves.toBeDefined();
    expect(tx.job.update).toHaveBeenCalledWith({
      where: { id: 'job-1' },
      data: { status: 'PUBLISHED' },
    });
  });

  it('preserves existing jobSkillIds when updating only customSkills', async () => {
    tx.jobSkill.findMany.mockResolvedValue([{ skillId: 'skill-old-1' }]);

    await service.updateJob('user-1', 'job-1', {
      customSkills: ['Latte Art'],
    });

    expect(tx.jobSkill.createMany).toHaveBeenCalledWith({
      data: [
        { jobId: 'job-1', skillId: 'skill-old-1' },
        { jobId: 'job-1', skillId: 'skill-new-1' },
      ],
    });
  });

  it('rejects pending applications and creates notifications on closeJob', async () => {
    const fullJob = { ...existingJob, status: 'FULL', title: 'Cashier' };
    tx.job.findFirst.mockResolvedValue(fullJob);
    tx.job.findUnique.mockResolvedValue({ ...fullJob, status: 'CLOSED' });
    tx.application.findMany.mockResolvedValue([
      { id: 'app-1', worker: { userId: 'worker-u1' } },
    ]);
    tx.application.updateMany.mockResolvedValue({ count: 1 });
    tx.notification.createMany.mockResolvedValue({ count: 1 });

    const res = await service.closeJob('user-1', 'job-1');

    expect(res).toMatchObject({
      status: 'CLOSED',
      closedPendingApplicationsCount: 1,
    });
    expect(tx.application.updateMany).toHaveBeenCalledTimes(1);
    expect(tx.notification.createMany).toHaveBeenCalledTimes(1);
  });

  it('auto-hides a FULL job after 3 active reports', async () => {
    tx.report.count.mockResolvedValue(3);

    const res = await service.reportJob(
      'worker-u2',
      'job-1',
      'Tin giả mạo',
      'Không đúng mô tả',
    );

    expect(res).toMatchObject({ reportId: 'report-3', autoHidden: true });
    expect(tx.job.updateMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { id: 'job-1', status: { in: ['PUBLISHED', 'FULL'] } },
        data: expect.objectContaining({ status: 'HIDDEN' }),
      }),
    );
  });
});