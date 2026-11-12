import {
  BadRequestException,
  HttpException,
  HttpStatus,
  Injectable,
  NotFoundException,
} from '@nestjs/common';

import { PrismaService } from '../prisma/prisma.service.js';
import { UpdateEmployerProfileDto } from './dto/update-employer-profile.dto.js';
import { SubmitVerificationDto } from './dto/submit-verification.dto.js';
import { LookupTaxCodeDto } from './dto/lookup-tax-code.dto.js';
import { TaxRegistryAdapter } from './tax-registry.adapter.js';
import { IdentityVerificationAdapter } from './identity-verification.adapter.js';
import { VerifyPhoneOtpDto } from './dto/verify-phone-otp.dto.js';

@Injectable()
export class EmployersService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly taxRegistryAdapter: TaxRegistryAdapter,
    private readonly identityVerificationAdapter: IdentityVerificationAdapter,
  ) {}

  async getMyProfile(userId: string) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: {
        userId,
      },

      include: {
        user: {
          select: {
            id: true,
            email: true,
            role: true,
            status: true,
            createdAt: true,
          },
        },
      },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Employer');
    }

    return employer;
  }

  async updateMyProfile(userId: string, dto: UpdateEmployerProfileDto) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: {
        userId,
      },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Employer');
    }

    const employerType = dto.employerType ?? employer.employerType;
    if (!employerType) {
      throw new BadRequestException(
        'Vui lòng chọn loại nhà tuyển dụng trước khi cập nhật hồ sơ',
      );
    }

    if (
      employer.employerType &&
      dto.employerType &&
      employer.employerType !== dto.employerType
    ) {
      throw new BadRequestException(
        'Không thể đổi loại nhà tuyển dụng sau khi đã chọn',
      );
    }

    if (
      employer.verificationStatus === 'PENDING' &&
      (dto.companyName !== undefined ||
        dto.contactName !== undefined ||
        dto.phone !== undefined ||
        dto.address !== undefined ||
        dto.taxCode !== undefined)
    ) {
      throw new BadRequestException(
        'Hồ sơ đang chờ Admin xác minh. Không thể chỉnh sửa thông tin xác minh.',
      );
    }

    const newCompanyName =
      dto.companyName !== undefined
        ? dto.companyName.trim()
        : employer.companyName;
    const newContactName =
      dto.contactName !== undefined
        ? this.normalizeNullableText(dto.contactName)
        : employer.contactName;
    const displayName =
      employerType === 'INDIVIDUAL'
        ? newContactName ?? newCompanyName
        : newCompanyName;
    const newTaxCode =
      dto.taxCode !== undefined
        ? this.normalizeNullableText(dto.taxCode)
        : employer.taxCode;
    const newPhone =
      dto.phone !== undefined
        ? this.normalizeNullableText(dto.phone)
        : employer.phone;
    const phoneChanged = newPhone !== employer.phone;
    const identityChanged =
      displayName !== employer.companyName ||
      newContactName !== employer.contactName ||
      newTaxCode !== employer.taxCode;
    const taxIdentityChanged =
      newCompanyName !== employer.companyName ||
      newTaxCode !== employer.taxCode;

    await this.prisma.employerProfile.update({
      where: {
        id: employer.id,
      },

      data: {
        ...(dto.employerType !== undefined && {
          employerType: dto.employerType,
        }),
        ...(!employer.employerType &&
          dto.employerType === 'INDIVIDUAL' &&
          employer.verificationStatus === 'PENDING' && {
            verificationStatus: 'UNVERIFIED',
            rejectionReason: null,
          }),
        ...((dto.companyName !== undefined ||
          (employerType === 'INDIVIDUAL' && dto.contactName !== undefined)) && {
          companyName: displayName,
        }),
        ...(dto.contactName !== undefined && {
          contactName: newContactName,
        }),
        ...(dto.phone !== undefined && {
          phone: newPhone,
        }),
        ...(phoneChanged && {
          phoneVerifiedAt: null,
          phoneOtpRequestedAt: null,
          phoneOtpRequestedFor: null,
          identityVerifiedAt: null,
          identityVerificationSessionId: null,
        }),
        ...(dto.description !== undefined && {
          description: this.normalizeNullableText(dto.description),
        }),
        ...(dto.address !== undefined && {
          address: this.normalizeNullableText(dto.address),
        }),
        ...(dto.logoUrl !== undefined && {
          logoUrl: this.normalizeNullableText(dto.logoUrl),
        }),
        ...(dto.taxCode !== undefined && {
          taxCode: newTaxCode,
        }),
        ...(dto.industry !== undefined && {
          industry: this.normalizeNullableText(dto.industry),
        }),
        ...(dto.companySize !== undefined && {
          companySize: this.normalizeNullableText(dto.companySize),
        }),
        ...(dto.website !== undefined && {
          website: this.normalizeNullableText(dto.website),
        }),
        ...(employer.verificationStatus === 'VERIFIED' &&
          identityChanged && {
            verificationStatus: 'UNVERIFIED',
            rejectionReason: null,
          }),
        ...(employer.taxVerifiedAt &&
          taxIdentityChanged && {
            taxVerifiedAt: null,
          }),
      },
    });

    return this.getMyProfile(userId);
  }

  private normalizeNullableText(value: string | null | undefined) {
    const normalized = value?.trim();
    return normalized ? normalized : null;
  }

  async getVerification(userId: string) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: {
        userId,
      },

      select: {
        id: true,
        companyName: true,
        taxCode: true,
        employerType: true,
        phone: true,
        phoneVerifiedAt: true,
        phoneOtpRequestedAt: true,
        identityVerificationSessionId: true,
        identityVerifiedAt: true,
        taxVerifiedAt: true,
        businessLicense: true,
        verificationStatus: true,
        rejectionReason: true,
      },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Employer');
    }

    return employer;
  }

  async lookupTaxCode(userId: string, dto: LookupTaxCodeDto) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: { userId },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Employer');
    }

    if (employer.employerType !== 'COMPANY') {
      throw new BadRequestException(
        'Tra cứu MST chỉ áp dụng cho tài khoản doanh nghiệp',
      );
    }

    const taxCode = dto.taxCode.trim();
    const registryRecord = await this.taxRegistryAdapter.lookup(taxCode);
    const taxIdentityChanged =
      employer.taxCode !== taxCode ||
      (registryRecord.active &&
        employer.companyName !== registryRecord.companyName);

    const updated = await this.prisma.employerProfile.update({
      where: { id: employer.id },
      data: {
        taxCode,
        ...(registryRecord.active
          ? {
              companyName: registryRecord.companyName,
              ...(registryRecord.registeredAddress
                ? { address: registryRecord.registeredAddress }
                : {}),
              taxVerifiedAt: new Date(),
            }
          : {
              taxVerifiedAt: null,
            }),
        ...(taxIdentityChanged &&
          employer.verificationStatus === 'VERIFIED' && {
            verificationStatus: 'UNVERIFIED',
            rejectionReason: null,
          }),
      },
      select: {
        companyName: true,
        address: true,
        taxCode: true,
        taxVerifiedAt: true,
        verificationStatus: true,
      },
    });

    return {
      ...updated,
      active: registryRecord.active,
      message: registryRecord.active
        ? 'Mã số thuế đang hoạt động và đã được đối chiếu.'
        : 'Mã số thuế được tìm thấy nhưng doanh nghiệp không ở trạng thái hoạt động.',
    };
  }

  async requestPhoneOtp(userId: string) {
    const employer = await this.getIndividualEmployer(userId);
    if (!employer.phone?.trim()) {
      throw new BadRequestException(
        'Vui lòng cập nhật số điện thoại trước khi xác minh',
      );
    }

    const now = new Date();
    const cooldownUntil = new Date(now.getTime() - 60_000);
    const claim = await this.prisma.employerProfile.updateMany({
      where: {
        id: employer.id,
        phone: employer.phone,
        OR: [
          { phoneOtpRequestedAt: null },
          { phoneOtpRequestedAt: { lte: cooldownUntil } },
        ],
      },
      data: {
        phoneOtpRequestedAt: now,
        phoneOtpRequestedFor: employer.phone,
      },
    });

    if (claim.count !== 1) {
      throw new HttpException(
        'Vui lòng đợi ít nhất 60 giây trước khi yêu cầu mã OTP tiếp theo.',
        HttpStatus.TOO_MANY_REQUESTS,
      );
    }

    try {
      await this.identityVerificationAdapter.requestPhoneOtp(employer.phone);
    } catch (error) {
      await this.prisma.employerProfile.updateMany({
        where: {
          id: employer.id,
          phoneOtpRequestedAt: now,
        },
        data: {
          phoneOtpRequestedAt: null,
          phoneOtpRequestedFor: null,
        },
      });
      throw error;
    }

    return {
      message: 'Đã yêu cầu gửi mã OTP.',
      expiresInSeconds: 300,
      retryAfterSeconds: 60,
    };
  }

  async verifyPhoneOtp(userId: string, dto: VerifyPhoneOtpDto) {
    const employer = await this.getIndividualEmployer(userId);
    const requestedAt = employer.phoneOtpRequestedAt;

    if (
      !employer.phone ||
      employer.phoneOtpRequestedFor !== employer.phone ||
      !requestedAt ||
      Date.now() - requestedAt.getTime() > 5 * 60_000
    ) {
      throw new BadRequestException(
        'Mã OTP đã hết hạn hoặc chưa được yêu cầu cho số điện thoại này.',
      );
    }

    const verified = await this.identityVerificationAdapter.verifyPhoneOtp(
      employer.phone,
      dto.code,
    );

    if (!verified) {
      throw new BadRequestException('Mã OTP không đúng hoặc đã hết hạn.');
    }

    await this.prisma.employerProfile.update({
      where: { id: employer.id },
      data: {
        phoneVerifiedAt: new Date(),
        phoneOtpRequestedAt: null,
        phoneOtpRequestedFor: null,
      },
    });

    return { phoneVerified: true };
  }

  async startIdentityVerification(userId: string) {
    const employer = await this.getIndividualEmployer(userId);
    if (!employer.phone || !employer.phoneVerifiedAt) {
      throw new BadRequestException(
        'Hãy xác minh số điện thoại trước khi xác minh danh tính.',
      );
    }

    const session = await this.identityVerificationAdapter.startIdentitySession(
      userId,
      employer.phone,
    );
    await this.prisma.employerProfile.update({
      where: { id: employer.id },
      data: {
        identityVerificationSessionId: session.sessionId,
        identityVerifiedAt: null,
      },
    });

    return {
      redirectUrl: session.redirectUrl,
      message: 'Hoàn tất eKYC tại trang đối tác, sau đó kiểm tra trạng thái.',
    };
  }

  async refreshIdentityVerification(userId: string) {
    const employer = await this.getIndividualEmployer(userId);
    if (!employer.identityVerificationSessionId || !employer.phoneVerifiedAt) {
      throw new BadRequestException('Chưa có phiên eKYC hợp lệ để kiểm tra.');
    }

    const status =
      await this.identityVerificationAdapter.getIdentitySessionStatus(
        employer.identityVerificationSessionId,
      );
    if (status === 'VERIFIED') {
      await this.prisma.employerProfile.update({
        where: { id: employer.id },
        data: { identityVerifiedAt: new Date() },
      });
    } else if (status === 'REJECTED') {
      await this.prisma.employerProfile.update({
        where: { id: employer.id },
        data: { identityVerifiedAt: null },
      });
    }

    return {
      status,
      verified: status === 'VERIFIED',
      message:
        status === 'VERIFIED'
          ? 'Danh tính đã được xác minh.'
          : status === 'REJECTED'
            ? 'Xác minh chưa thành công. Bạn có thể bắt đầu phiên eKYC mới.'
            : 'Phiên eKYC vẫn đang được xử lý.',
    };
  }

  private async getIndividualEmployer(userId: string) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: { userId },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Employer');
    }
    if (employer.employerType !== 'INDIVIDUAL') {
      throw new BadRequestException(
        'Xác minh cá nhân chỉ áp dụng cho tài khoản Cá nhân / Hộ gia đình',
      );
    }

    return employer;
  }

  async submitVerification(
    userId: string,
    dto: SubmitVerificationDto,
    businessLicense: string,
  ) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: {
        userId,
      },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Employer');
    }

    if (employer.employerType !== 'COMPANY') {
      throw new BadRequestException(
        'Xác minh giấy phép kinh doanh chỉ áp dụng cho tài khoản doanh nghiệp',
      );
    }

    if (employer.verificationStatus === 'PENDING') {
      throw new BadRequestException('Yêu cầu xác minh đang chờ Admin xử lý');
    }

    if (employer.verificationStatus === 'VERIFIED') {
      throw new BadRequestException('Employer đã được xác minh');
    }

    if (!employer.companyName || !employer.address) {
      throw new BadRequestException(
        'Vui lòng hoàn thiện tên doanh nghiệp và địa chỉ trước khi gửi xác minh',
      );
    }

    return this.prisma.employerProfile.update({
      where: {
        id: employer.id,
      },

      data: {
        taxCode: dto.taxCode,
        businessLicense,

        verificationStatus: 'PENDING',
        rejectionReason: null,
      },

      select: {
        id: true,
        companyName: true,
        taxCode: true,
        businessLicense: true,
        verificationStatus: true,
        rejectionReason: true,
      },
    });
  }

  async getVerificationFile(userId: string) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: {
        userId,
      },

      select: {
        businessLicense: true,
      },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Employer');
    }

    if (!employer.businessLicense) {
      throw new NotFoundException('Employer chưa có giấy phép kinh doanh');
    }

    return employer.businessLicense;
  }
}
