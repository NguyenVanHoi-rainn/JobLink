import base64
import io
import json
from math import atan2, cos, radians, sin, sqrt
import re
from typing import Optional

from fastapi import FastAPI
from pydantic import BaseModel, Field
from sentence_transformers import SentenceTransformer

try:
    from pypdf import PdfReader
except ImportError:
    PdfReader = None

app = FastAPI(
    title="JobLink AI Service",
    version="1.2.0",
)

MODEL_NAME = "paraphrase-multilingual-MiniLM-L12-v2"

print("Loading AI model...")
model = SentenceTransformer(MODEL_NAME)
print("AI model loaded.")

_LABEL_EMBEDDING_CACHE: dict[tuple[str, ...], object] = {}


def encode_labels_cached(labels: list[str]):
    key = tuple(labels)
    cached = _LABEL_EMBEDDING_CACHE.get(key)
    if cached is not None:
        return cached

    embeddings = model.encode(labels, normalize_embeddings=True)
    if len(_LABEL_EMBEDDING_CACHE) >= 32:
        _LABEL_EMBEDDING_CACHE.clear()
    _LABEL_EMBEDDING_CACHE[key] = embeddings
    return embeddings


def normalize(text: str) -> str:
    return text.strip().lower()


# =========================================================
# SHARED DISTANCE & TIME HELPERS
# =========================================================


class WorkerAvailability(BaseModel):
    dayOfWeek: str
    startTime: str
    endTime: str


def haversine_km(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    earth_radius = 6371.0
    d_lat = radians(lat2 - lat1)
    d_lon = radians(lon2 - lon1)

    a = (
        sin(d_lat / 2) ** 2
        + cos(radians(lat1)) * cos(radians(lat2)) * sin(d_lon / 2) ** 2
    )
    c = 2 * atan2(sqrt(a), sqrt(1 - a))
    return earth_radius * c


def time_to_minutes(value: Optional[str]) -> Optional[int]:
    if not value:
        return None
    try:
        parts = value.strip().split(":")
        if len(parts) < 2:
            return None
        hour = int(parts[0])
        minute = int(parts[1])
        if not (0 <= hour <= 23 and 0 <= minute <= 59):
            return None
        return hour * 60 + minute
    except (TypeError, ValueError):
        return None


def interval_segments(start: int, end: int) -> list[tuple[int, int]]:
    if end > start:
        return [(start, end)]
    if end == start:
        return []
    return [(start, 1440), (0, end)]


def overlap_minutes(
    start_a: int,
    end_a: int,
    start_b: int,
    end_b: int,
) -> int:
    segments_a = interval_segments(start_a, end_a)
    segments_b = interval_segments(start_b, end_b)
    total = 0

    for a_start, a_end in segments_a:
        for b_start, b_end in segments_b:
            start = max(a_start, b_start)
            end = min(a_end, b_end)
            if end > start:
                total += end - start

    return total


def interval_duration(start: int, end: int) -> int:
    return sum(
        segment_end - segment_start
        for segment_start, segment_end in interval_segments(start, end)
    )


def compute_schedule_overlap_ratio(
    worker_availabilities: list[WorkerAvailability],
    work_days: list[str],
    start_time: Optional[str],
    end_time: Optional[str],
    flexible_schedule: bool = False,
) -> Optional[float]:
    if flexible_schedule:
        return 1.0

    if (
        not worker_availabilities
        or not work_days
        or not start_time
        or not end_time
    ):
        return None

    job_start = time_to_minutes(start_time)
    job_end = time_to_minutes(end_time)
    if job_start is None or job_end is None:
        return None

    job_duration = interval_duration(job_start, job_end)
    if job_duration <= 0:
        return None

    worker_by_day: dict[str, list[WorkerAvailability]] = {}
    for availability in worker_availabilities:
        day = availability.dayOfWeek.strip().upper()
        if day:
            worker_by_day.setdefault(day, []).append(availability)

    day_scores: list[float] = []
    for raw_day in work_days:
        day = raw_day.strip().upper()
        availabilities = worker_by_day.get(day, [])
        best_score = 0.0

        for availability in availabilities:
            worker_start = time_to_minutes(availability.startTime)
            worker_end = time_to_minutes(availability.endTime)
            if worker_start is None or worker_end is None:
                continue

            overlap = overlap_minutes(
                job_start,
                job_end,
                worker_start,
                worker_end,
            )
            score = min(1.0, overlap / job_duration)
            best_score = max(best_score, score)

        day_scores.append(best_score)

    if not day_scores:
        return None

    return sum(day_scores) / len(day_scores)


@app.get("/health")
def health():
    return {
        "status": "ok",
        "model": MODEL_NAME,
    }


# =========================================================
# CANDIDATE MATCH + QUICK SCAN SUMMARY
# =========================================================


class CandidateMatchRequest(BaseModel):
    jobTitle: str
    jobDescription: Optional[str] = ""
    jobCategory: Optional[str] = None
    requiredSkills: list[str] = Field(default_factory=list)

    # Tọa độ & khung giờ tin tuyển dụng (optional)
    jobLatitude: Optional[float] = None
    jobLongitude: Optional[float] = None
    jobWorkDays: list[str] = Field(default_factory=list)
    jobStartTime: Optional[str] = None
    jobEndTime: Optional[str] = None
    jobFlexibleSchedule: bool = False
    urgentJob: bool = False

    # Hồ sơ Worker & chỉ số tốc độ từ Backend
    workerBio: Optional[str] = None
    workerSkills: list[str] = Field(default_factory=list)
    workerCategories: list[str] = Field(default_factory=list)
    experiences: list[str] = Field(default_factory=list)
    workerLatitude: Optional[float] = None
    workerLongitude: Optional[float] = None
    workerAvailabilities: list[WorkerAvailability] = Field(default_factory=list)

    distanceKm: Optional[float] = None
    availabilityScore: Optional[float] = None
    isAvailableNow: bool = False
    reliabilityScore: Optional[float] = None
    completedAppointments: int = 0
    noShowCount: int = 0


class CandidateMatchResponse(BaseModel):
    matchingScore: float
    semanticScore: float
    skillScore: float
    categoryScore: float
    distanceKm: Optional[float] = None
    availabilityScore: Optional[float] = None
    quickSummary: Optional[str] = None
    quickScanLines: list[str] = Field(default_factory=list)
    reasons: list[str] = Field(default_factory=list)


@app.post(
    "/candidate-match",
    response_model=CandidateMatchResponse,
)
def candidate_match(data: CandidateMatchRequest):
    job_text = " ".join(
        item
        for item in [
            data.jobTitle,
            data.jobDescription or "",
            data.jobCategory or "",
            " ".join(data.requiredSkills),
        ]
        if item
    ).strip()

    worker_text = " ".join(
        item
        for item in [
            data.workerBio or "",
            " ".join(data.workerSkills),
            " ".join(data.workerCategories),
            " ".join(data.experiences),
        ]
        if item
    ).strip() or "part time worker"

    embeddings = model.encode(
        [job_text, worker_text],
        normalize_embeddings=True,
    )

    semantic_score = max(0.0, min(1.0, float(embeddings[0] @ embeddings[1]))) * 100

    required_skills = {
        normalize(skill) for skill in data.requiredSkills if skill.strip()
    }
    worker_skills_map = {
        normalize(skill): skill.strip()
        for skill in data.workerSkills
        if skill.strip()
    }
    matched_skill_keys = required_skills & set(worker_skills_map.keys())
    matched_skills_display = sorted(
        worker_skills_map[k] for k in matched_skill_keys
    )

    if required_skills:
        skill_score = (len(matched_skill_keys) / len(required_skills)) * 100
    else:
        skill_score = 100.0

    category_score = 0.0
    if data.jobCategory:
        worker_categories = {
            normalize(category)
            for category in data.workerCategories
            if category.strip()
        }
        if normalize(data.jobCategory) in worker_categories:
            category_score = 100.0

    # Khoảng cách địa lý (ưu tiên giá trị đã tính sẵn từ Backend nếu có)
    distance_km: Optional[float] = data.distanceKm
    if (
        distance_km is None
        and data.jobLatitude is not None
        and data.jobLongitude is not None
        and data.workerLatitude is not None
        and data.workerLongitude is not None
    ):
        raw_dist = haversine_km(
            data.jobLatitude,
            data.jobLongitude,
            data.workerLatitude,
            data.workerLongitude,
        )
        distance_km = round(raw_dist, 1)

    distance_score: Optional[float] = None
    if distance_km is not None:
        if distance_km <= 3:
            distance_score = 100.0
        elif distance_km <= 7:
            distance_score = 85.0
        elif distance_km <= 15:
            distance_score = 65.0
        else:
            distance_score = 35.0

    # Độ khớp lịch rảnh (ưu tiên giá trị đã tính sẵn từ Backend nếu có)
    availability_score: Optional[float] = data.availabilityScore
    if availability_score is None:
        avail_ratio = compute_schedule_overlap_ratio(
            worker_availabilities=data.workerAvailabilities,
            work_days=data.jobWorkDays,
            start_time=data.jobStartTime,
            end_time=data.jobEndTime,
            flexible_schedule=data.jobFlexibleSchedule,
        )
        if avail_ratio is not None:
            availability_score = round(avail_ratio * 100, 2)

    # Trọng số động (không phạt khi thiếu tọa độ/lịch rảnh)
    weighted_sum = (
        semantic_score * 0.45 + skill_score * 0.25 + category_score * 0.10
    )
    total_weight = 0.45 + 0.25 + 0.10

    if availability_score is not None:
        weighted_sum += availability_score * 0.12
        total_weight += 0.12

    if distance_score is not None:
        weighted_sum += distance_score * 0.08
        total_weight += 0.08

    matching_score = round(weighted_sum / total_weight, 2)

    # CÁC DÒNG TÓM TẮT ĐẮT GIÁ NHẤT (Candidate Quick Scan)
    scan_lines: list[str] = []

    if data.isAvailableNow:
        scan_lines.append("Sẵn sàng đi làm ngay")

    if distance_km is not None:
        scan_lines.append(
            "Cách chỗ làm < 0.1 km"
            if distance_km < 0.1
            else f"Cách chỗ làm {distance_km:.1f} km"
        )

    if data.jobFlexibleSchedule:
        scan_lines.append("Lịch làm linh hoạt")
    elif availability_score is not None:
        if availability_score >= 80:
            scan_lines.append(f"Khớp {round(availability_score)}% lịch làm")
        elif availability_score >= 40:
            scan_lines.append(f"Khớp một phần lịch ({round(availability_score)}%)")
        else:
            scan_lines.append("Lịch rảnh chưa trùng nhiều")

    clean_experiences = [exp.strip() for exp in data.experiences if exp.strip()]
    if matched_skills_display:
        skills_text = ", ".join(matched_skills_display[:3])
        if clean_experiences:
            scan_lines.append(f"Kỹ năng: {skills_text} • {clean_experiences[0][:40]}")
        else:
            scan_lines.append(f"Kỹ năng: {skills_text}")
    elif clean_experiences:
        scan_lines.append(f"Kinh nghiệm: {clean_experiences[0][:55]}")
    elif data.workerSkills:
        scan_lines.append(f"Kỹ năng: {', '.join(data.workerSkills[:3])}")
    else:
        scan_lines.append("Lao động phổ thông, sẵn sàng nhận việc")

    if data.reliabilityScore is not None:
        scan_lines.append(
            f"Uy tín {round(data.reliabilityScore)}% ({data.completedAppointments} ca hoàn thành)"
        )

    quick_summary = " • ".join(scan_lines[:4])

    # Chi tiết lý do đầy đủ
    reasons: list[str] = []
    if required_skills:
        reasons.append(
            f"Khớp {len(matched_skill_keys)}/{len(required_skills)} kỹ năng yêu cầu."
        )
    if category_score == 100:
        reasons.append("Ngành nghề quan tâm phù hợp với công việc.")
    if semantic_score >= 60:
        reasons.append("Hồ sơ và kinh nghiệm tương thích tốt với mô tả công việc.")

    return CandidateMatchResponse(
        matchingScore=matching_score,
        semanticScore=round(semantic_score, 2),
        skillScore=round(skill_score, 2),
        categoryScore=round(category_score, 2),
        distanceKm=distance_km,
        availabilityScore=availability_score,
        quickSummary=quick_summary,
        quickScanLines=scan_lines[:4],
        reasons=reasons,
    )


# =========================================================
# JOB RECOMMENDATIONS
# =========================================================


class RecommendationJob(BaseModel):
    jobId: str
    title: str
    description: Optional[str] = ""
    category: Optional[str] = ""
    skills: list[str] = Field(default_factory=list)
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    salary: Optional[float] = None
    salaryType: Optional[str] = None
    shiftType: Optional[str] = None
    workType: Optional[str] = None
    flexibleSchedule: bool = False
    startTime: Optional[str] = None
    endTime: Optional[str] = None
    workDays: list[str] = Field(default_factory=list)


class JobRecommendationRequest(BaseModel):
    workerSkills: list[str] = Field(default_factory=list)
    workerCategories: list[str] = Field(default_factory=list)
    workerAvailabilities: list[WorkerAvailability] = Field(default_factory=list)
    workerExperienceText: Optional[str] = ""
    workerLatitude: Optional[float] = None
    workerLongitude: Optional[float] = None
    workerMaxDistanceKm: Optional[int] = None
    workerPreferredMinSalary: Optional[float] = None
    workerPreferredSalaryType: Optional[str] = None
    jobs: list[RecommendationJob]


def calculate_salary_score(
    request: JobRecommendationRequest,
    job: RecommendationJob,
) -> Optional[float]:
    preferred_salary = request.workerPreferredMinSalary
    preferred_type = request.workerPreferredSalaryType
    if (
        preferred_salary is None
        or preferred_type is None
        or job.salary is None
        or job.salaryType is None
    ):
        return None
    if preferred_type.strip().upper() != job.salaryType.strip().upper():
        return None
    if preferred_salary <= 0 or job.salary >= preferred_salary:
        return 1.0
    return max(0.0, min(1.0, job.salary / preferred_salary))


def calculate_distance_score(
    request: JobRecommendationRequest,
    job: RecommendationJob,
) -> tuple[Optional[float], Optional[float]]:
    if (
        request.workerLatitude is None
        or request.workerLongitude is None
        or job.latitude is None
        or job.longitude is None
    ):
        return (None, None)

    distance = haversine_km(
        request.workerLatitude,
        request.workerLongitude,
        job.latitude,
        job.longitude,
    )

    if (
        request.workerMaxDistanceKm is not None
        and request.workerMaxDistanceKm > 0
    ):
        if distance <= request.workerMaxDistanceKm:
            score = round(
                1.0 - 0.25 * (distance / request.workerMaxDistanceKm),
                4,
            )
        else:
            score = 0.15
        return (score, distance)

    if distance <= 5:
        score = 1.0
    elif distance <= 10:
        score = 0.85
    elif distance <= 20:
        score = 0.65
    elif distance <= 40:
        score = 0.40
    else:
        score = 0.20

    return (score, distance)


@app.post("/job-recommendations")
def job_recommendations(request: JobRecommendationRequest):
    if not request.jobs:
        return {"recommendations": []}

    worker_text = " ".join(
        request.workerSkills
        + request.workerCategories
        + [request.workerExperienceText or ""]
    ).strip() or "part time worker"

    job_texts = [
        " ".join(
            [
                job.title,
                job.description or "",
                job.category or "",
                " ".join(job.skills),
            ]
        ).strip()
        for job in request.jobs
    ]

    worker_embedding = model.encode([worker_text], normalize_embeddings=True)[0]
    job_embeddings = model.encode(job_texts, normalize_embeddings=True)

    worker_skills = {
        s.strip().lower() for s in request.workerSkills if s.strip()
    }
    worker_categories = {
        c.strip().lower() for c in request.workerCategories if c.strip()
    }

    recommendations = []

    for index, job in enumerate(request.jobs):
        semantic_score = max(
            0.0, min(1.0, float(worker_embedding @ job_embeddings[index]))
        )

        required_skills = {
            s.strip().lower() for s in job.skills if s.strip()
        }
        if required_skills:
            matched_skills = worker_skills & required_skills
            skill_score = len(matched_skills) / len(required_skills)
        else:
            matched_skills = set()
            skill_score = 0.7

        category_name = (job.category or "").strip().lower()
        category_score = (
            1.0 if category_name and category_name in worker_categories else 0.0
        )

        availability_score = compute_schedule_overlap_ratio(
            worker_availabilities=request.workerAvailabilities,
            work_days=job.workDays,
            start_time=job.startTime,
            end_time=job.endTime,
            flexible_schedule=job.flexibleSchedule,
        )
        distance_score, distance = calculate_distance_score(request, job)
        salary_score = calculate_salary_score(request, job)

        weighted_sum = (
            semantic_score * 0.40
            + skill_score * 0.25
            + category_score * 0.15
        )
        total_weight = 0.40 + 0.25 + 0.15

        if availability_score is not None:
            weighted_sum += availability_score * 0.20
            total_weight += 0.20
        if distance_score is not None:
            weighted_sum += distance_score * 0.08
            total_weight += 0.08
        if salary_score is not None:
            weighted_sum += salary_score * 0.07
            total_weight += 0.07

        final_score = (
            max(0.0, min(1.0, weighted_sum / total_weight))
            if total_weight > 0
            else 0.0
        )
        score = round(final_score * 100, 2)

        reasons: list[str] = []
        if semantic_score >= 0.60:
            reasons.append("Nội dung công việc phù hợp với hồ sơ của bạn")
        if matched_skills:
            reasons.append("Kỹ năng phù hợp: " + ", ".join(sorted(matched_skills)))
        if category_score == 1.0:
            reasons.append("Công việc thuộc lĩnh vực bạn quan tâm")
        if job.flexibleSchedule:
            reasons.append("Thời gian làm việc linh hoạt theo lịch của bạn")
        elif availability_score is not None:
            if availability_score >= 0.80:
                reasons.append("Lịch làm việc phù hợp tốt với thời gian rảnh của bạn")
            elif availability_score >= 0.40:
                reasons.append("Lịch làm việc phù hợp một phần với thời gian rảnh của bạn")
        if distance is not None and (
            distance <= 10
            or (
                request.workerMaxDistanceKm is not None
                and distance <= request.workerMaxDistanceKm
            )
        ):
            reasons.append(
                "Công việc rất gần vị trí của bạn (< 0.1 km)"
                if distance < 0.1
                else f"Công việc cách vị trí của bạn khoảng {distance:.1f} km"
            )
        if salary_score is not None:
            if salary_score >= 1.0:
                reasons.append("Mức lương đáp ứng mức mong muốn của bạn")
            elif salary_score >= 0.80:
                reasons.append("Mức lương gần với mức mong muốn của bạn")
        if not reasons:
            reasons.append("Công việc có một số đặc điểm phù hợp với hồ sơ")

        recommendations.append(
            {
                "jobId": job.jobId,
                "score": score,
                "distanceKm": round(distance, 1) if distance is not None else None,
                "reasons": reasons,
            }
        )

    recommendations.sort(key=lambda item: item["score"], reverse=True)
    return {"recommendations": recommendations}


# =========================================================
# 10-SECOND QUICK JOB PARSER (WITH BENEFITS & URGENT)
# =========================================================


class QuickJobParseRequest(BaseModel):
    prompt: str
    availableCategories: list[str] = Field(default_factory=list)
    availableSkills: list[str] = Field(default_factory=list)


class QuickJobParseResponse(BaseModel):
    title: str
    headcount: int
    salary: Optional[float] = None
    salaryType: str
    shiftType: str
    startTime: str
    endTime: str
    workDays: list[str]
    workType: str
    payoutFrequency: str
    experienceLevel: str
    urgent: bool = False
    locationHint: Optional[str] = None
    suggestedCategoryName: Optional[str] = None
    suggestedSkillNames: list[str] = Field(default_factory=list)
    benefits: list[str] = Field(default_factory=list)
    benefitsJson: Optional[str] = None
    description: str
    requirements: str


SKILL_KEYWORDS = {
    "Pha chế": ["cafe", "cà phê", "trà sữa", "pha chế", "barista", "bartender", "quán nước"],
    "Phục vụ": ["phục vụ", "bưng bê", "nhà hàng", "quán ăn", "order", "chạy bàn", "tiệc cưới", "buffet"],
    "Phụ bếp": ["phụ bếp", "đứng bếp", "sơ chế", "rửa bát", "rửa chén", "bếp ăn", "cơm văn phòng"],
    "Buồng phòng": ["buồng phòng", "housekeeping", "khách sạn", "homestay", "resort", "dọn phòng"],
    "Công nhân sản xuất": ["công nhân", "khu công nghiệp", "kcn", "nhà máy", "xưởng", "dây chuyền", "chế biến"],
    "Lắp ráp linh kiện": ["lắp ráp", "linh kiện", "điện tử", "bo mạch", "hàn", "kỹ thuật điện"],
    "May mặc - Da giày": ["may mặc", "công nhân may", "vắt sổ", "cắt chỉ", "ủi đồ", "da giày", "xưởng may"],
    "Kiểm tra chất lượng (QC/QA)": ["qc", "qa", "kiểm hàng", "kiểm lỗi", "kcs", "đóng gói thành phẩm"],
    "Vận hành máy": ["vận hành máy", "đứng máy", "cơ khí", "tiện", "phay", "cnc", "ép nhựa"],
    "Kho bãi - Bốc xếp": ["kho", "đóng gói", "bốc xếp", "soạn hàng", "xuất nhập kho", "kiểm kho", "phân loại hàng"],
    "Giao hàng - Shipper": ["giao hàng", "shipper", "vận chuyển", "xe máy", "giao nhận", "chuyển phát"],
    "Tài xế - Phụ xe": ["tài xế", "lái xe", "phụ xe", "bằng b2", "bằng c", "xe tải", "lơ xe"],
    "Bán hàng - Thu ngân": ["bán hàng", "thu ngân", "shop", "cửa hàng", "siêu thị", "tiện lợi", "cashier"],
    "Tư vấn - CSKH": ["tư vấn", "cskh", "chăm sóc khách hàng", "telesale", "gọi điện", "trực page", "trực chat"],
    "PG / PB - Tiếp thị": ["pg", "pb", "tiếp thị", "sampling", "activation", "giới thiệu sản phẩm", "thị trường"],
    "Nhân viên sự kiện": ["sự kiện", "event", "hội chợ", "triển lãm", "concert", "lễ tân", "set up", "chạy chương trình"],
    "Phát tờ rơi - Khảo sát": ["tờ rơi", "khảo sát", "survey", "treo băng rôn", "quảng cáo"],
    "Chụp ảnh - Quay dựng": ["chụp ảnh", "quay phim", "edit video", "livestream", "mẫu ảnh", "tiktok"],
    "Hành chính - Nhập liệu": ["nhập liệu", "văn phòng", "hành chính", "excel", "word", "đánh máy", "trực tổng đài"],
    "Gia sư - Trợ giảng": ["gia sư", "trợ giảng", "dạy kèm", "tiếng anh", "toán", "trung tâm anh ngữ"],
    "Bảo vệ - An ninh": ["bảo vệ", "trông xe", "giữ xe", "an ninh", "tuần tra", "gác cổng"],
    "Tạp vụ - Vệ sinh": ["tạp vụ", "dọn dẹp", "vệ sinh", "giúp việc", "lau dọn", "vệ sinh công nghiệp"],
}

BENEFIT_KEYWORDS = {
    "Bao ăn theo ca": ["bao ăn", "hỗ trợ cơm", "ăn trưa", "ăn tối", "có cơm"],
    "Gửi xe miễn phí": ["gửi xe", "free xe", "miễn phí xe"],
    "Thưởng chuyên cần": ["chuyên cần", "thưởng thêm", "thưởng doanh số", "hoa hồng"],
    "Hỗ trợ đồng phục": ["đồng phục", "cấp áo"],
    "Chia tiền Tip": ["tip", "tiền bo"],
    "Phụ cấp xăng xe": ["xăng xe", "phụ cấp đi lại"],
}

ORDERED_WEEKDAYS = [
    "MONDAY",
    "TUESDAY",
    "WEDNESDAY",
    "THURSDAY",
    "FRIDAY",
    "SATURDAY",
    "SUNDAY",
]


def _extract_work_days(lower: str) -> list[str]:
    if "cả tuần" in lower or "full tuần" in lower:
        return list(ORDERED_WEEKDAYS)
    if "cuối tuần" in lower:
        return ["SATURDAY", "SUNDAY"]

    range_match = re.search(
        r"(?:t|thứ\s*)([2-7])\s*(?:-|đến|tới)\s*(?:(t|thứ\s*)([2-7])|(cn|chủ nhật))",
        lower,
    )
    if range_match:
        start_idx = int(range_match.group(1)) - 2
        end_idx = (
            6
            if range_match.group(4) is not None
            else int(range_match.group(3)) - 2
        )
        if 0 <= start_idx <= end_idx <= 6:
            return ORDERED_WEEKDAYS[start_idx : end_idx + 1]

    # Bắt các ngày lẻ được liệt kê (ví dụ: t2, t4, t6 hoặc thứ 3, chủ nhật)
    picked: list[str] = []
    day_patterns = [
        (r"\b(?:t2|thứ\s*2)\b", "MONDAY"),
        (r"\b(?:t3|thứ\s*3)\b", "TUESDAY"),
        (r"\b(?:t4|thứ\s*4)\b", "WEDNESDAY"),
        (r"\b(?:t5|thứ\s*5)\b", "THURSDAY"),
        (r"\b(?:t6|thứ\s*6)\b", "FRIDAY"),
        (r"\b(?:t7|thứ\s*7)\b", "SATURDAY"),
        (r"\b(?:cn|chủ\s*nhật)\b", "SUNDAY"),
    ]
    for pattern, day_enum in day_patterns:
        if re.search(pattern, lower):
            picked.append(day_enum)

    if picked:
        return picked

    return [
        "MONDAY",
        "TUESDAY",
        "WEDNESDAY",
        "THURSDAY",
        "FRIDAY",
        "SATURDAY",
    ]


def _extract_location_hint(text: str) -> Optional[str]:
    loc_match = re.search(
        r"(?:(?:tại|ở|khu vực)\s+)?("
        r"(?:quận|q\.|huyện|tp\.?|thành phố|phường|p\.)\s*[^,.\n]+|"
        r"(?:(?<=tại\s)|(?<=ở\s)|(?<=khu vực\s))[^,.\n]+"
        r")",
        text,
        re.IGNORECASE,
    )
    if not loc_match:
        return None

    candidate = loc_match.group(1).strip()
    candidate = re.split(
        r"\s+(?:lương|mức lương|ca\s|từ\s|\d{1,2}\s*[h:]|\d+(?:[.,]\d+)?\s*(?:k|nghìn|triệu|tr|đ)|full|part|cuối tuần|cả tuần|bao ăn|gửi xe)\b",
        candidate,
        maxsplit=1,
        flags=re.IGNORECASE,
    )[0].strip(" -–:,.")

    return candidate or None


@app.post(
    "/parse-quick-job",
    response_model=QuickJobParseResponse,
)
def parse_quick_job(req: QuickJobParseRequest):
    text = req.prompt.strip()
    lower = text.lower()

    hc_match = re.search(r"(?:cần|tuyển)\s*(?:gấp\s*)?(\d+)", lower)
    headcount = max(1, int(hc_match.group(1))) if hc_match else 1

    urgent = any(
        kw in lower
        for kw in ["tuyển gấp", "cần gấp", "đi làm ngay", "làm ngay", "hôm nay", "ngày mai"]
    )

    salary: Optional[float] = None
    salary_type = "HOURLY"
    sal_match = re.search(
        r"(\d+(?:[.,]\d+)?)\s*(k|nghìn|triệu|tr)\s*(?:/\s*1?\s*(h|giờ|ca|ngày|tháng))?",
        lower,
    )
    if sal_match:
        val = float(sal_match.group(1).replace(",", "."))
        unit = sal_match.group(2)
        period = sal_match.group(3) or (
            "tháng" if unit in ["triệu", "tr"] else "h"
        )
        salary = float(
            int(val * 1_000_000)
            if unit in ["triệu", "tr"]
            else int(val * 1_000)
        )
        salary_type = {
            "h": "HOURLY",
            "giờ": "HOURLY",
            "ca": "SHIFT",
            "ngày": "DAILY",
            "tháng": "MONTHLY",
        }.get(period, "HOURLY")
    else:
        raw_vnd_match = re.search(
            r"(\d{1,3}(?:[.,]\d{3})+|\d{4,})\s*(?:đ|vnđ|vnd)?\s*(?:/\s*1?\s*(h|giờ|ca|ngày|tháng))",
            lower,
        )
        if raw_vnd_match:
            digits = re.sub(r"[.,]", "", raw_vnd_match.group(1))
            salary = float(int(digits))
            period = raw_vnd_match.group(2)
            salary_type = {
                "h": "HOURLY",
                "giờ": "HOURLY",
                "ca": "SHIFT",
                "ngày": "DAILY",
                "tháng": "MONTHLY",
            }.get(period, "HOURLY")

    time_match = re.search(
        r"(\d{1,2})\s*(?:h|giờ|:)\s*(\d{2})?\s*(?:-|đến|tới)\s*(\d{1,2})\s*(?:h|giờ|:)\s*(\d{2})?",
        lower,
    )
    if time_match:
        start_h = min(23, int(time_match.group(1)))
        start_m = min(59, int(time_match.group(2) or 0))
        end_h = min(23, int(time_match.group(3)))
        end_m = min(59, int(time_match.group(4) or 0))
        start_time = f"{start_h:02d}:{start_m:02d}"
        end_time = f"{end_h:02d}:{end_m:02d}"
    else:
        start_time, end_time = "08:00", "17:00"

    shift_type = "FLEXIBLE"
    if "sáng" in lower:
        shift_type = "MORNING"
    elif "chiều" in lower:
        shift_type = "AFTERNOON"
    elif "tối" in lower:
        shift_type = "EVENING"
    elif "đêm" in lower or "khuya" in lower:
        shift_type = "NIGHT"

    work_days = _extract_work_days(lower)
    work_type = (
        "FULL_TIME"
        if ("full" in lower or "toàn thời gian" in lower or salary_type == "MONTHLY")
        else "PART_TIME"
    )
    payout_frequency = (
        "AFTER_SHIFT"
        if ("theo ca" in lower or "theo ngày" in lower or "trong ngày" in lower)
        else ("MONTHLY" if salary_type == "MONTHLY" else "WEEKLY")
    )
    experience_level = "NO_EXPERIENCE"

    matched_keywords = [
        skill
        for skill, kws in SKILL_KEYWORDS.items()
        if any(kw in lower for kw in kws)
    ]

    extracted_benefits = [
        label
        for label, kws in BENEFIT_KEYWORDS.items()
        if any(kw in lower for kw in kws)
    ]

    prompt_embedding = model.encode([text], normalize_embeddings=True)[0]

    suggested_category: Optional[str] = None
    if req.availableCategories:
        cat_embeddings = encode_labels_cached(req.availableCategories)
        scores = [
            float(prompt_embedding @ cat_embeddings[i])
            for i in range(len(req.availableCategories))
        ]
        best_idx = max(range(len(scores)), key=lambda i: scores[i])
        if scores[best_idx] >= 0.25:
            suggested_category = req.availableCategories[best_idx]

    suggested_skills: list[str] = []
    if req.availableSkills:
        matched_keywords_lower = {kw.lower() for kw in matched_keywords}
        for skill_name in req.availableSkills:
            s_lower = skill_name.lower()
            if s_lower in lower or s_lower in matched_keywords_lower:
                suggested_skills.append(skill_name)

        if not suggested_skills:
            skill_embeddings = encode_labels_cached(req.availableSkills)
            for i, skill_name in enumerate(req.availableSkills):
                if float(prompt_embedding @ skill_embeddings[i]) >= 0.42:
                    suggested_skills.append(skill_name)
    else:
        suggested_skills = matched_keywords

    location_hint = _extract_location_hint(text)

    role_label = (
        suggested_skills[0]
        if suggested_skills
        else (matched_keywords[0] if matched_keywords else "nhân viên")
    ).lower()
    prefix = "Tuyển gấp" if urgent else "Tuyển"
    title = f"{prefix} {headcount} {role_label}" + (
        f" - {location_hint}" if location_hint else ""
    )

    benefit_line = (
        f"\n- Quyền lợi: {', '.join(extracted_benefits)}."
        if extracted_benefits
        else ""
    )
    description = (
        f"Mô tả công việc: {text}.\n"
        f"- Số lượng cần tuyển: {headcount} người.\n"
        f"- Thời gian làm việc: {start_time} - {end_time}."
        f"{benefit_line}\n"
        f"- Môi trường làm việc thân thiện, nhận việc đi làm ngay."
    )
    requirements = (
        "Nhanh nhẹn, trung thực, đi làm đúng giờ. "
        "Không yêu cầu kinh nghiệm, sẽ được hướng dẫn khi nhận việc."
    )

    return QuickJobParseResponse(
        title=title,
        headcount=headcount,
        salary=salary,
        salaryType=salary_type,
        shiftType=shift_type,
        startTime=start_time,
        endTime=end_time,
        workDays=work_days,
        workType=work_type,
        payoutFrequency=payout_frequency,
        experienceLevel=experience_level,
        urgent=urgent,
        locationHint=location_hint,
        suggestedCategoryName=suggested_category,
        suggestedSkillNames=suggested_skills[:5],
        benefits=extracted_benefits,
        benefitsJson=json.dumps(extracted_benefits, ensure_ascii=False)
        if extracted_benefits
        else None,
        description=description,
        requirements=requirements,
    )


# =========================================================
# SMART CV AUTO-FILL PARSER (PDF / TEXT)
# =========================================================


class CvParseRequest(BaseModel):
    fileBase64: Optional[str] = None
    rawText: Optional[str] = None
    availableSkills: list[str] = Field(default_factory=list)
    availableCategories: list[str] = Field(default_factory=list)


class ParsedWorkExperience(BaseModel):
    companyName: str
    position: str
    description: Optional[str] = None
    startDate: str
    endDate: Optional[str] = None
    isCurrent: bool = False


class CvParseResponse(BaseModel):
    fullName: Optional[str] = None
    phone: Optional[str] = None
    bio: Optional[str] = None
    suggestedSkillNames: list[str] = Field(default_factory=list)
    suggestedCategoryNames: list[str] = Field(default_factory=list)
    experiences: list[ParsedWorkExperience] = Field(default_factory=list)
    extractedTextLength: int = 0


def _extract_pdf_text(file_base64: Optional[str], raw_text: Optional[str]) -> str:
    if raw_text and raw_text.strip():
        return raw_text.strip()

    if not file_base64 or PdfReader is None:
        return ""

    try:
        payload = file_base64.split(",", 1)[-1].strip()
        pdf_bytes = base64.b64decode(payload)
        reader = PdfReader(io.BytesIO(pdf_bytes))
        pages_text = [page.extract_text() or "" for page in reader.pages[:6]]
        return "\n".join(pages_text).strip()
    except Exception:
        return ""


@app.post(
    "/parse-cv",
    response_model=CvParseResponse,
)
def parse_cv(req: CvParseRequest):
    text = _extract_pdf_text(req.fileBase64, req.rawText)
    if not text:
        return CvParseResponse(extractedTextLength=0)

    lines = [line.strip() for line in text.splitlines() if line.strip()]
    lower = text.lower()

    # 1. Số điện thoại Việt Nam
    phone_match = re.search(
        r"(?:\+84|84|0)(?:3|5|7|8|9)\d(?:[\s.\-]?\d){7}",
        text,
    )
    phone = re.sub(r"[\s.\-]", "", phone_match.group(0)) if phone_match else None
    if phone and phone.startswith("+84"):
        phone = "0" + phone[3:]
    elif phone and phone.startswith("84") and len(phone) == 11:
        phone = "0" + phone[2:]

    # 2. Họ tên (dòng ngắn đầu CV không chứa số/ký tự đặc biệt)
    full_name: Optional[str] = None
    ignored_headers = {
        "curriculum vitae",
        "resume",
        "cv",
        "sơ yếu lý lịch",
        "thông tin cá nhân",
        "hồ sơ xin việc",
    }
    for line in lines[:6]:
        cleaned = re.sub(r"\s+", " ", line).strip()
        if cleaned.lower() in ignored_headers:
            continue
        if (
            2 <= len(cleaned.split()) <= 5
            and len(cleaned) <= 45
            and not re.search(r"[\d@:/\\|]", cleaned)
        ):
            full_name = cleaned
            break

    # 3. Bio / Mục tiêu nghề nghiệp
    bio_lines = [
        line
        for line in lines[1:12]
        if 25 <= len(line) <= 220 and "@" not in line and not line.lower().startswith("sdt")
    ]
    bio = " ".join(bio_lines[:2])[:350] if bio_lines else None

    # 4. Kỹ năng & ngành nghề phù hợp
    matched_keywords = [
        skill
        for skill, kws in SKILL_KEYWORDS.items()
        if any(kw in lower for kw in kws)
    ]

    cv_embedding = model.encode([text[:2000]], normalize_embeddings=True)[0]

    suggested_skills: list[str] = []
    if req.availableSkills:
        matched_kw_lower = {kw.lower() for kw in matched_keywords}
        for skill_name in req.availableSkills:
            s_lower = skill_name.lower()
            if s_lower in lower or s_lower in matched_kw_lower:
                suggested_skills.append(skill_name)

        if len(suggested_skills) < 3:
            skill_embeddings = encode_labels_cached(req.availableSkills)
            scored_skills = [
                (skill_name, float(cv_embedding @ skill_embeddings[i]))
                for i, skill_name in enumerate(req.availableSkills)
                if skill_name not in suggested_skills
            ]
            scored_skills.sort(key=lambda item: item[1], reverse=True)
            for skill_name, score in scored_skills[:4]:
                if score >= 0.36:
                    suggested_skills.append(skill_name)
    else:
        suggested_skills = matched_keywords

    suggested_categories: list[str] = []
    if req.availableCategories:
        cat_embeddings = encode_labels_cached(req.availableCategories)
        scored_cats = [
            (cat_name, float(cv_embedding @ cat_embeddings[i]))
            for i, cat_name in enumerate(req.availableCategories)
        ]
        scored_cats.sort(key=lambda item: item[1], reverse=True)
        for cat_name, score in scored_cats[:2]:
            if score >= 0.28:
                suggested_categories.append(cat_name)

    # 5. Trích xuất kinh nghiệm làm việc từ các mốc thời gian (MM/YYYY - MM/YYYY)
    experiences: list[ParsedWorkExperience] = []
    date_range_pattern = re.compile(
        r"((?:0?[1-9]|1[0-2])/)?(20\d{2})\s*(?:-|–|đến|tới)\s*((?:0?[1-9]|1[0-2])/)?(20\d{2}|hiện tại|nay|present)",
        re.IGNORECASE,
    )

    for idx, line in enumerate(lines):
        match = date_range_pattern.search(line)
        if not match or len(experiences) >= 4:
            continue

        start_month = (match.group(1) or "01/").rstrip("/").zfill(2)
        start_year = match.group(2)
        start_date = f"{start_year}-{start_month}-01"

        raw_end = match.group(4).lower()
        is_current = raw_end in {"hiện tại", "nay", "present"}
        end_date: Optional[str] = None
        if not is_current:
            end_month = (match.group(3) or "12/").rstrip("/").zfill(2)
            end_date = f"{raw_end}-{end_month}-01"

        context_before = lines[idx - 1] if idx > 0 else ""
        context_after = lines[idx + 1] if idx + 1 < len(lines) else ""
        stripped_line = date_range_pattern.sub("", line).strip(" -–:|•")

        position = stripped_line or context_before or "Nhân viên"
        company = context_after if stripped_line else (context_before or "Đơn vị làm việc")
        if position == company:
            company = "Đơn vị làm việc"

        experiences.append(
            ParsedWorkExperience(
                companyName=company[:100],
                position=position[:100],
                description=context_after[:250] if context_after and context_after != company else None,
                startDate=start_date,
                endDate=end_date,
                isCurrent=is_current,
            )
        )

    return CvParseResponse(
        fullName=full_name,
        phone=phone,
        bio=bio,
        suggestedSkillNames=suggested_skills[:6],
        suggestedCategoryNames=suggested_categories,
        experiences=experiences,
        extractedTextLength=len(text),
    )