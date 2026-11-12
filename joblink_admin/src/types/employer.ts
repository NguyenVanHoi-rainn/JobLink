export interface EmployerVerification {
  id: string;
  employerType?: 'COMPANY' | 'INDIVIDUAL' | null;
  companyName: string;
  contactName?: string | null;
  phone?: string | null;
  phoneVerifiedAt?: string | null;
  identityVerifiedAt?: string | null;
  description?: string;
  address?: string;
  logoUrl?: string;
  taxCode?: string;
  industry?: string | null;
  companySize?: string | null;
  website?: string | null;
  taxVerifiedAt?: string | null;
  businessLicense?: string;
  verificationStatus: 'UNVERIFIED' | 'PENDING' | 'VERIFIED' | 'REJECTED';
  phoneVerifiedAt?: string | null;
  identityVerifiedAt?: string | null;
  taxVerifiedAt?: string | null;
  rejectionReason?: string;
  user: {
    id: string;
    email: string;
    status: string;
    createdAt: string;
  };
}