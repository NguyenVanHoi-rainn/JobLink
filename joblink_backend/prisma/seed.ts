/// <reference types="node" />
import 'dotenv/config';
import { PrismaPg } from '@prisma/adapter-pg';
import { Pool } from 'pg';
import { PrismaClient } from '../src/generated/prisma/client';

const pool = new Pool({
  connectionString: process.env.DATABASE_URL,
});
const adapter = new PrismaPg(pool);
const prisma = new PrismaClient({ adapter });

const TAXONOMY_DATA: Record<string, string[]> = {
  'Pha chế (Barista / Bartender)': [
    'Pha chế cà phê máy',
    'Pha chế trà sữa / đồ uống',
    'Vệ sinh an toàn thực phẩm',
  ],
  'Phục vụ': ['Bưng bê / Phục vụ bàn', 'Ngoại hình ưa nhìn'],
  'Phụ bếp': ['Sơ chế nguyên liệu', 'Vệ sinh an toàn thực phẩm'],
  'Bếp chính': ['Sơ chế nguyên liệu', 'Vệ sinh an toàn thực phẩm'],
  'Thu ngân': ['Sử dụng máy POS / Tính tiền', 'Trung thực, cẩn thận'],
  'Tạp vụ / Rửa chén': ['Chịu được áp lực cao'],
  'Lễ tân nhà hàng': ['Ngoại hình ưa nhìn', 'Giao tiếp tốt'],
  'Bán lẻ / Cửa hàng tiện lợi': [
    'Sắp xếp, trưng bày hàng hóa',
    'Kiểm kê tồn kho',
    'Sử dụng máy POS / Tính tiền',
  ],
  'Tư vấn bán hàng': ['Tư vấn sản phẩm', 'Giao tiếp tốt'],
  'Chăm sóc khách hàng (CSKH)': ['Giao tiếp tốt', 'Giải quyết vấn đề'],
  'Trực page / Chốt đơn online': ['Chốt đơn / Telesales', 'Đánh máy / Nhập liệu nhanh'],
  'PG / PB / Tiếp thị': ['Ngoại hình ưa nhìn', 'Giao tiếp tốt'],
  'Sự kiện (Event)': ['Nhanh nhẹn, hoạt bát', 'Làm việc nhóm'],
  'Tiệc cưới / Hội nghị': ['Bưng bê / Phục vụ bàn', 'Đúng giờ, kỷ luật'],
  'Phát tờ rơi / Roadshow': ['Nhanh nhẹn, hoạt bát', 'Có xe máy cá nhân'],
  'Livestream / Mẫu ảnh': [
    'Livestream bán hàng',
    'Ngoại hình ưa nhìn',
    'Quay dựng video (CapCut)',
  ],
  'Rạp phim / Khu vui chơi': ['Giao tiếp tốt', 'Nhanh nhẹn, hoạt bát'],
  'Kho bãi / Đóng gói': ['Đóng gói hàng hóa', 'Kiểm kê tồn kho'],
  'Bốc xếp': ['Bốc xếp hàng nặng', 'Chịu được áp lực cao'],
  'Kiểm kê hàng hóa': ['Kiểm kê tồn kho', 'Trung thực, cẩn thận'],
  'Giao hàng': ['Thông thạo đường phố', 'Có xe máy cá nhân'],
  'Tài xế / Lái xe': ['Bằng lái xe ô tô (B1/B2)', 'Thông thạo đường phố'],
  'Gia sư': ['Truyền đạt dễ hiểu', 'Tiếng Anh giao tiếp'],
  'Trợ giảng': ['Quản lý lớp học', 'Tiếng Anh giao tiếp'],
  'Hành chính / Nhập liệu': ['Tin học văn phòng (Word, Excel)', 'Đánh máy / Nhập liệu nhanh'],
  'Cộng tác viên Content': ['Quay dựng video (CapCut)', 'Thiết kế cơ bản (Canva)'],
  'Giúp việc / Vệ sinh theo giờ': ['Trung thực, cẩn thận'],
  'Bảo vệ / Trông xe': ['Đúng giờ, kỷ luật', 'Trung thực, cẩn thận'],
};

const GENERAL_SOFT_SKILLS = [
  'Giao tiếp tốt',
  'Nhanh nhẹn, hoạt bát',
  'Đúng giờ, kỷ luật',
  'Chịu được áp lực cao',
  'Làm việc nhóm',
  'Trung thực, cẩn thận',
  'Giải quyết vấn đề',
];

async function main() {
  for (const skillName of GENERAL_SOFT_SKILLS) {
    await prisma.skill.upsert({
      where: { name: skillName },
      update: { status: true },
      create: { name: skillName, categoryId: null, status: true },
    });
  }

  for (const [categoryName, skills] of Object.entries(TAXONOMY_DATA)) {
    const category = await prisma.category.upsert({
      where: { name: categoryName },
      update: { status: true },
      create: { name: categoryName, status: true },
    });

    for (const skillName of skills) {
      await prisma.skill.upsert({
        where: { name: skillName },
        update: { categoryId: category.id, status: true },
        create: { name: skillName, categoryId: category.id, status: true },
      });
    }
  }

  console.log('Seed taxonomy thành công!');
}

main()
  .catch((e) => {
    console.error(e);
    throw e;
  })
  .finally(async () => {
    await prisma.$disconnect();
    await pool.end();
  });