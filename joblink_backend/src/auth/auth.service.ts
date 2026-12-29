import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  HttpException,
  HttpStatus,
  Injectable,
  InternalServerErrorException,
  Logger,
  UnauthorizedException,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import * as bcrypt from 'bcrypt';
import { randomInt } from 'node:crypto';
import { OAuth2Client } from 'google-auth-library';

import { PrismaService } from '../prisma/prisma.service.js';
import { GoogleLoginDto } from './dto/google-login.dto.js';
import { LoginDto } from './dto/login.dto.js';
import {
  RegisterDto,
  RegisterRole,
} from './dto/register.dto.js';
import { SendPhoneOtpDto } from './dto/send-phone-otp.dto.js';
import { VerifyPhoneOtpDto } from './dto/verify-phone-otp.dto.js';
import { normalizeVnPhone } from './utils/phone.util.js';
import {
  ForgotPasswordDto,
  ResetPasswordDto,
  VerifyResetOtpDto,
} from './dto/password-reset.dto.js';

@Injectable()
export class AuthService {
  private readonly logger = new Logger(AuthService.name);
  private readonly googleClient = new OAuth2Client();

  private readonly otpTtlMs = 5 * 60 * 1000;        // 5 phút
  private readonly otpCooldownMs = 60 * 1000;       // 60 giây gửi lại
  private readonly otpMaxAttempts = 5;
  private readonly resetTokenTtlMs = 10 * 60 * 1000; // 10 phút sau khi xác thực OTP

  constructor(
    private readonly prisma: PrismaService,
    private readonly jwtService: JwtService,
  ) {}

  async register(dto: RegisterDto) {
    const existingUser = await this.prisma.user.findUnique({
      where: { email: dto.email },
    });

    if (existingUser) {
      throw new ConflictException('Email đã được sử dụng');
    }

    const passwordHash = await bcrypt.hash(dto.password, 10);

    if (dto.role === RegisterRole.EMPLOYER && !dto.employerType) {
      throw new ConflictException('Vui lòng chọn loại nhà tuyển dụng');
    }

    const user = await this.prisma.$transaction(async (tx) => {
      const createdUser = await tx.user.create({
        data: {
          email: dto.email,
          passwordHash,
          role: dto.role,
        },
      });

      if (dto.role === RegisterRole.WORKER) {
        await tx.workerProfile.create({
          data: {
            userId: createdUser.id,
            fullName: dto.name,
          },
        });
      }

      if (dto.role === RegisterRole.EMPLOYER) {
        await tx.employerProfile.create({
          data: {
            userId: createdUser.id,
            companyName: dto.name,
            contactName: dto.name,
            phone: dto.phone?.trim() || null,
            employerType: dto.employerType,
          },
        });
      }

      return createdUser;
    });

    const accessToken = await this.generateToken(user.id, user.email, user.role);

    return {
      message: 'Đăng ký thành công',
      accessToken,
      user: {
        id: user.id,
        email: user.email,
        phone: user.phone,
        role: user.role,
        status: user.status,
      },
    };
  }

  async login(dto: LoginDto) {
    const user = await this.prisma.user.findUnique({
      where: { email: dto.email },
    });

    if (!user) {
      throw new UnauthorizedException('Email hoặc mật khẩu không đúng');
    }

    if (!user.passwordHash) {
      throw new UnauthorizedException(
        'Tài khoản này không sử dụng mật khẩu. Vui lòng đăng nhập bằng Google hoặc số điện thoại.',
      );
    }

    const passwordMatched = await bcrypt.compare(dto.password, user.passwordHash);

    if (!passwordMatched) {
      throw new UnauthorizedException('Email hoặc mật khẩu không đúng');
    }

    if (user.status === 'LOCKED') {
      throw new UnauthorizedException('Tài khoản đã bị khóa');
    }

    const accessToken = await this.generateToken(user.id, user.email, user.role);

    return {
      message: 'Đăng nhập thành công',
      accessToken,
      user: {
        id: user.id,
        email: user.email,
        phone: user.phone,
        role: user.role,
        status: user.status,
      },
    };
  }

  // ==================== ĐĂNG NHẬP GOOGLE (WORKER & EMPLOYER) ====================

  async googleLogin(dto: GoogleLoginDto) {
    const audiences = [
      process.env.GOOGLE_WEB_CLIENT_ID,
      process.env.GOOGLE_ANDROID_CLIENT_ID,
    ]
      .map((v) => v?.trim())
      .filter((v): v is string => Boolean(v));

    if (audiences.length === 0) {
      throw new InternalServerErrorException(
        'Backend chưa cấu hình GOOGLE_WEB_CLIENT_ID',
      );
    }

    let payload;
    try {
      const ticket = await this.googleClient.verifyIdToken({
        idToken: dto.idToken,
        audience: audiences,
      });
      payload = ticket.getPayload();
    } catch {
      throw new UnauthorizedException('Token Google không hợp lệ hoặc đã hết hạn');
    }

    if (!payload?.sub || !payload.email) {
      throw new UnauthorizedException('Không lấy được thông tin tài khoản Google');
    }

    if (!payload.email_verified) {
      throw new UnauthorizedException('Email Google chưa được xác thực');
    }

    const googleId = payload.sub;
    const email = payload.email.trim().toLowerCase();
    const displayName = payload.name?.trim() || email.split('@')[0];
    const avatarUrl = payload.picture?.trim() || null;

    // 1. Đã liên kết googleId trước đó
    let user = await this.prisma.user.findUnique({
      where: { googleId },
    });

    // 2. Chưa có googleId nhưng đã tồn tại tài khoản cùng email -> tự liên kết
    if (!user) {
      const existingByEmail = await this.prisma.user.findUnique({
        where: { email },
      });

      if (existingByEmail) {
        if (existingByEmail.googleId && existingByEmail.googleId !== googleId) {
          throw new ConflictException(
            'Email này đã được liên kết với tài khoản Google khác',
          );
        }

        if (existingByEmail.status === 'LOCKED') {
          throw new UnauthorizedException('Tài khoản đã bị khóa');
        }

        if (existingByEmail.role === 'ADMIN') {
          throw new ForbiddenException(
            'Ứng dụng mobile không dành cho tài khoản Admin',
          );
        }

        user = await this.prisma.user.update({
          where: { id: existingByEmail.id },
          data: { googleId },
        });
      }
    }

    if (user) {
      if (user.status === 'LOCKED') {
        throw new UnauthorizedException('Tài khoản đã bị khóa');
      }

      if (user.role === 'ADMIN') {
        throw new ForbiddenException(
          'Ứng dụng mobile không dành cho tài khoản Admin',
        );
      }

      const accessToken = await this.generateToken(user.id, user.email, user.role);

      return {
        needsRegistration: false,
        message: 'Đăng nhập Google thành công',
        accessToken,
        user: {
          id: user.id,
          email: user.email,
          phone: user.phone,
          role: user.role,
          status: user.status,
        },
      };
    }

    // 3. Tài khoản mới hoàn toàn -> nếu chưa chọn vai trò thì trả cờ để app hiện chọn vai trò
    if (!dto.role) {
      return {
        needsRegistration: true,
        profile: {
          email,
          name: displayName,
          avatarUrl,
        },
      };
    }

    if (dto.role === RegisterRole.EMPLOYER && !dto.employerType) {
      throw new BadRequestException('Vui lòng chọn loại nhà tuyển dụng');
    }

    const created = await this.prisma.$transaction(async (tx) => {
      const createdUser = await tx.user.create({
        data: {
          email,
          googleId,
          passwordHash: null,
          role: dto.role!,
        },
      });

      if (dto.role === RegisterRole.WORKER) {
        await tx.workerProfile.create({
          data: {
            userId: createdUser.id,
            fullName: displayName,
            avatarUrl,
          },
        });
      } else {
        await tx.employerProfile.create({
          data: {
            userId: createdUser.id,
            companyName: displayName,
            contactName: displayName,
            avatarUrl,
            phone: dto.phone?.trim() || null,
            employerType: dto.employerType!,
          },
        });
      }

      return createdUser;
    });

    const accessToken = await this.generateToken(
      created.id,
      created.email,
      created.role,
    );

    return {
      needsRegistration: false,
      isNewUser: true,
      message: 'Đăng ký và đăng nhập Google thành công',
      accessToken,
      user: {
        id: created.id,
        email: created.email,
        phone: created.phone,
        role: created.role,
        status: created.status,
      },
    };
  }

  // ==================== ĐĂNG NHẬP SĐT + OTP (CHỈ WORKER) ====================

  async sendPhoneOtp(dto: SendPhoneOtpDto) {
    const { e164, local } = normalizeVnPhone(dto.phone);

    const existingOwner = await this.findWorkerByPhone(e164, local);

    const latestOtp = await this.prisma.phoneOtp.findFirst({
      where: { phone: e164 },
      orderBy: { createdAt: 'desc' },
    });

    if (latestOtp) {
      const elapsedMs = Date.now() - latestOtp.createdAt.getTime();
      if (elapsedMs < this.otpCooldownMs) {
        const retryAfter = Math.ceil((this.otpCooldownMs - elapsedMs) / 1000);
        throw new HttpException(
          `Vui lòng chờ ${retryAfter} giây trước khi gửi lại mã OTP`,
          HttpStatus.TOO_MANY_REQUESTS,
        );
      }
    }

    const otp = randomInt(100000, 1000000).toString();
    const codeHash = await bcrypt.hash(otp, 10);
    const expiresAt = new Date(Date.now() + this.otpTtlMs);

    await this.prisma.$transaction(async (tx) => {
      // Vô hiệu hóa các mã OTP cũ chưa dùng của số này
      await tx.phoneOtp.updateMany({
        where: { phone: e164, consumedAt: null },
        data: { consumedAt: new Date() },
      });

      await tx.phoneOtp.create({
        data: {
          phone: e164,
          codeHash,
          expiresAt,
        },
      });
    });

    const isDevOtp = process.env.OTP_DEV_MODE === 'true';

    // TODO (triển khai thật): gọi nhà cung cấp SMS (eSMS / Stringee / SpeedSMS...) tại đây
    if (isDevOtp) {
      this.logger.warn(`[DEV OTP] ${e164} => ${otp}`);
    } else {
      this.logger.log(`Đã phát sinh OTP cho ${e164} (cần kết nối cổng SMS để gửi)`);
    }

    return {
      message: isDevOtp
        ? 'Đã tạo mã OTP thử nghiệm (chế độ dev)'
        : 'Mã OTP đã được gửi đến số điện thoại của bạn',
      expiresInSeconds: this.otpTtlMs / 1000,
      resendAfterSeconds: this.otpCooldownMs / 1000,
      isNewUser: !existingOwner,
      ...(isDevOtp ? { devOtp: otp } : {}),
    };
  }

  async verifyPhoneOtp(dto: VerifyPhoneOtpDto) {
    const { e164, local } = normalizeVnPhone(dto.phone);

    const record = await this.prisma.phoneOtp.findFirst({
      where: {
        phone: e164,
        consumedAt: null,
      },
      orderBy: { createdAt: 'desc' },
    });

    if (!record) {
      throw new UnauthorizedException(
        'Chưa có mã OTP hợp lệ. Vui lòng yêu cầu gửi mã mới.',
      );
    }

    if (record.expiresAt.getTime() < Date.now()) {
      throw new UnauthorizedException('Mã OTP đã hết hạn. Vui lòng gửi lại.');
    }

    if (record.attempts >= this.otpMaxAttempts) {
      throw new UnauthorizedException(
        'Bạn đã nhập sai quá số lần cho phép. Vui lòng gửi lại mã OTP mới.',
      );
    }

    const matched = await bcrypt.compare(dto.otp.trim(), record.codeHash);

    if (!matched) {
      await this.prisma.phoneOtp.update({
        where: { id: record.id },
        data: { attempts: { increment: 1 } },
      });
      throw new UnauthorizedException('Mã OTP không chính xác');
    }

    const existingOwner = await this.findWorkerByPhone(e164, local);
    const cleanFullName = dto.fullName?.trim();

    const { user, isNewUser } = await this.prisma.$transaction(async (tx) => {
      // Đánh dấu OTP đã dùng nguyên tử (ngăn dùng lại khi gửi 2 request cùng lúc)
      const claimed = await tx.phoneOtp.updateMany({
        where: {
          id: record.id,
          consumedAt: null,
          expiresAt: { gt: new Date() },
        },
        data: { consumedAt: new Date() },
      });

      if (claimed.count !== 1) {
        throw new UnauthorizedException('Mã OTP đã được sử dụng hoặc đã hết hạn');
      }

      if (existingOwner) {
        const updatedUser = await tx.user.update({
          where: { id: existingOwner.id },
          data: { phone: existingOwner.phone ?? e164 },
        });

        await tx.workerProfile.update({
          where: { userId: existingOwner.id },
          data: {
            isPhoneVerified: true,
            phone: local,
          },
        });

        return { user: updatedUser, isNewUser: false };
      }

      const createdUser = await tx.user.create({
        data: {
          email: null,
          phone: e164,
          passwordHash: null,
          role: RegisterRole.WORKER,
        },
      });

      await tx.workerProfile.create({
        data: {
          userId: createdUser.id,
          fullName: cleanFullName || `Ứng viên ${local.slice(-4)}`,
          phone: local,
          isPhoneVerified: true,
        },
      });

      return { user: createdUser, isNewUser: true };
    });

    const accessToken = await this.generateToken(user.id, user.email, user.role);

    return {
      message: isNewUser
        ? 'Tạo tài khoản và đăng nhập thành công'
        : 'Đăng nhập bằng số điện thoại thành công',
      isNewUser,
      accessToken,
      user: {
        id: user.id,
        email: user.email,
        phone: user.phone,
        role: user.role,
        status: user.status,
      },
    };
  }

  private async findWorkerByPhone(e164: string, local: string) {
    const userByPhone = await this.prisma.user.findUnique({
      where: { phone: e164 },
    });

    if (userByPhone) {
      if (userByPhone.role !== 'WORKER') {
        throw new ForbiddenException(
          'Đăng nhập bằng số điện thoại chỉ dành cho tài khoản Người tìm việc',
        );
      }
      if (userByPhone.status === 'LOCKED') {
        throw new UnauthorizedException('Tài khoản đã bị khóa');
      }
      return userByPhone;
    }

    // Dự phòng nếu Worker cũ đã nhập SĐT trong hồ sơ WorkerProfile nhưng chưa gán User.phone
    const profileMatches = await this.prisma.workerProfile.findMany({
      where: { phone: { in: [e164, local] } },
      include: { user: true },
    });

    if (profileMatches.length > 1) {
      throw new ConflictException(
        'Số điện thoại đang trùng ở nhiều hồ sơ. Vui lòng đăng nhập bằng email.',
      );
    }

    if (profileMatches.length === 1) {
      const owner = profileMatches[0].user;
      if (owner.role !== 'WORKER') {
        throw new ForbiddenException(
          'Đăng nhập bằng số điện thoại chỉ dành cho tài khoản Người tìm việc',
        );
      }
      if (owner.status === 'LOCKED') {
        throw new UnauthorizedException('Tài khoản đã bị khóa');
      }
      return owner;
    }

    // Nếu SĐT chỉ thuộc về Employer -> không tạo trùng thành Worker khác nếu muốn tách bạch rõ
    const employerMatch = await this.prisma.employerProfile.findFirst({
      where: { phone: { in: [e164, local] } },
      select: { id: true },
    });
    if (employerMatch) {
      throw new ForbiddenException(
        'Số điện thoại này đang thuộc tài khoản Nhà tuyển dụng. Vui lòng đăng nhập bằng email hoặc Google.',
      );
    }

    return null;
  }

  // ==================== QUÊN MẬT KHẨU (EMAIL) ====================

  async forgotPassword(dto: ForgotPasswordDto) {
    const email = dto.email.trim().toLowerCase();
    const isDevOtp = process.env.OTP_DEV_MODE === 'true';

    // Chống spam gửi liên tục
    const latestOtp = await this.prisma.passwordResetOtp.findFirst({
      where: { email },
      orderBy: { createdAt: 'desc' },
    });

    if (latestOtp) {
      const elapsedMs = Date.now() - latestOtp.createdAt.getTime();
      if (elapsedMs < this.otpCooldownMs) {
        const retryAfter = Math.ceil((this.otpCooldownMs - elapsedMs) / 1000);
        throw new HttpException(
          `Vui lòng chờ ${retryAfter} giây trước khi gửi lại mã OTP`,
          HttpStatus.TOO_MANY_REQUESTS,
        );
      }
    }

    const user = await this.prisma.user.findFirst({
      where: { email: { equals: email, mode: 'insensitive' } },
      select: { id: true, status: true },
    });

    const neutralMessage =
      'Nếu email tồn tại trên hệ thống, mã xác thực 6 chữ số đã được gửi.';

    if (!user) {
      if (isDevOtp) {
        this.logger.warn(
          `[DEV RESET OTP] Không tìm thấy tài khoản với email: ${email}`,
        );
      }
      return {
        message: neutralMessage,
        expiresInSeconds: this.otpTtlMs / 1000,
        resendAfterSeconds: this.otpCooldownMs / 1000,
      };
    }

    if (user.status === 'LOCKED') {
      if (isDevOtp) {
        throw new UnauthorizedException('Tài khoản đã bị khóa');
      }
      return {
        message: neutralMessage,
        expiresInSeconds: this.otpTtlMs / 1000,
        resendAfterSeconds: this.otpCooldownMs / 1000,
      };
    }

    const otp = randomInt(100000, 1000000).toString();
    const codeHash = await bcrypt.hash(otp, 10);
    const expiresAt = new Date(Date.now() + this.otpTtlMs);

    await this.prisma.$transaction(async (tx) => {
      await tx.passwordResetOtp.updateMany({
        where: { email, consumedAt: null },
        data: { consumedAt: new Date() },
      });

      await tx.passwordResetOtp.create({
        data: {
          userId: user.id,
          email,
          codeHash,
          expiresAt,
        },
      });
    });

    // TODO (production): gửi OTP qua SMTP / Resend / Brevo tại đây
    if (isDevOtp) {
      this.logger.warn(`[DEV RESET OTP] ${email} => ${otp}`);
    } else {
      this.logger.log(`Đã phát sinh OTP đặt lại mật khẩu cho ${email}`);
    }

    return {
      message: isDevOtp
        ? 'Đã tạo mã OTP đặt lại mật khẩu thử nghiệm (chế độ dev)'
        : neutralMessage,
      expiresInSeconds: this.otpTtlMs / 1000,
      resendAfterSeconds: this.otpCooldownMs / 1000,
      ...(isDevOtp ? { devOtp: otp } : {}),
    };
  }

  async verifyPasswordResetOtp(dto: VerifyResetOtpDto) {
    const email = dto.email.trim().toLowerCase();

    const record = await this.prisma.passwordResetOtp.findFirst({
      where: {
        email,
        consumedAt: null,
        verifiedAt: null,
      },
      orderBy: { createdAt: 'desc' },
    });

    if (!record) {
      throw new UnauthorizedException(
        'Chưa có mã OTP hợp lệ. Vui lòng yêu cầu gửi mã mới.',
      );
    }

    if (record.expiresAt.getTime() < Date.now()) {
      throw new UnauthorizedException('Mã OTP đã hết hạn. Vui lòng gửi lại.');
    }

    if (record.attempts >= this.otpMaxAttempts) {
      throw new UnauthorizedException(
        'Bạn đã nhập sai quá số lần cho phép. Vui lòng gửi lại mã OTP mới.',
      );
    }

    const matched = await bcrypt.compare(dto.otp.trim(), record.codeHash);

    if (!matched) {
      await this.prisma.passwordResetOtp.update({
        where: { id: record.id },
        data: { attempts: { increment: 1 } },
      });
      throw new UnauthorizedException('Mã OTP không chính xác');
    }

    const user = await this.prisma.user.findUnique({
      where: { id: record.userId },
      select: { id: true, status: true },
    });

    if (!user || user.status === 'LOCKED') {
      throw new UnauthorizedException('Tài khoản không khả dụng hoặc đã bị khóa');
    }

    const claimed = await this.prisma.passwordResetOtp.updateMany({
      where: {
        id: record.id,
        consumedAt: null,
        verifiedAt: null,
        expiresAt: { gt: new Date() },
        attempts: { lt: this.otpMaxAttempts },
      },
      data: {
        verifiedAt: new Date(),
        expiresAt: new Date(Date.now() + this.resetTokenTtlMs),
      },
    });

    if (claimed.count !== 1) {
      throw new UnauthorizedException('Mã OTP đã được sử dụng hoặc đã hết hạn');
    }

    const resetToken = await this.jwtService.signAsync(
      {
        sub: user.id,
        otpId: record.id,
        purpose: 'PASSWORD_RESET',
      },
      {
        secret: this.getResetTokenSecret(),
        expiresIn: '10m',
      },
    );

    return {
      message: 'Xác thực OTP thành công',
      resetToken,
      expiresInSeconds: this.resetTokenTtlMs / 1000,
    };
  }

  async resetPassword(dto: ResetPasswordDto) {
    let payload: { sub?: string; otpId?: string; purpose?: string };
    try {
      payload = await this.jwtService.verifyAsync(dto.resetToken, {
        secret: this.getResetTokenSecret(),
      });
    } catch {
      throw new UnauthorizedException(
        'Phiên đặt lại mật khẩu không hợp lệ hoặc đã hết hạn. Vui lòng thử lại.',
      );
    }

    if (
      payload.purpose !== 'PASSWORD_RESET' ||
      !payload.sub ||
      !payload.otpId
    ) {
      throw new UnauthorizedException('Token đặt lại mật khẩu không hợp lệ');
    }

    const userId = payload.sub;
    const otpId = payload.otpId;
    const passwordHash = await bcrypt.hash(dto.newPassword, 10);

    await this.prisma.$transaction(async (tx) => {
      const claimed = await tx.passwordResetOtp.updateMany({
        where: {
          id: otpId,
          userId,
          verifiedAt: { not: null },
          consumedAt: null,
          expiresAt: { gt: new Date() },
        },
        data: { consumedAt: new Date() },
      });

      if (claimed.count !== 1) {
        throw new UnauthorizedException(
          'Phiên đặt lại mật khẩu đã được sử dụng hoặc đã hết hạn.',
        );
      }

      const user = await tx.user.findUnique({
        where: { id: userId },
        select: { id: true, status: true },
      });

      if (!user || user.status === 'LOCKED') {
        throw new UnauthorizedException(
          'Tài khoản không khả dụng hoặc đã bị khóa',
        );
      }

      await tx.user.update({
        where: { id: user.id },
        data: { passwordHash },
      });

      // Vô hiệu hóa mọi OTP đặt lại mật khẩu còn mở của tài khoản này
      await tx.passwordResetOtp.updateMany({
        where: { userId: user.id, consumedAt: null },
        data: { consumedAt: new Date() },
      });
    });

    return {
      message: 'Đặt lại mật khẩu thành công.',
    };
  }

  private getResetTokenSecret(): string {
    const explicit = process.env.JWT_RESET_SECRET?.trim();
    if (explicit) return explicit;
    const base = process.env.JWT_SECRET?.trim();
    if (!base) {
      throw new InternalServerErrorException('Backend chưa cấu hình JWT_SECRET');
    }
    return `${base}:password-reset`;
  }

  private async generateToken(
    userId: string,
    email: string | null,
    role: string,
  ) {
    return this.jwtService.signAsync({
      sub: userId,
      email,
      role,
    });
  }
}