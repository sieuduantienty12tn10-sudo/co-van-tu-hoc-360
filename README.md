# CỐ VẤN TỰ HỌC 360

Nền tảng hỗ trợ học sinh THPT (lớp 10–12) xây dựng thói quen tự học, lập kế hoạch, luyện tập và theo dõi tiến độ.

## Chạy thử
- Mở trực tiếp file \`index.html\` bằng trình duyệt.
- Hoặc chạy local server: \`python -m http.server 8000\`, sau đó truy cập \`http://localhost:8000\`.

## Triển khai GitHub Pages
1. Vào **Settings → Pages** của repository.
2. Trong **Build and deployment**, chọn **Deploy from a branch**.
3. Chọn branch **main**, thư mục **/(root)** rồi nhấn **Save**.
4. Đợi GitHub Pages hoàn tất triển khai. Địa chỉ thường có dạng \`https://<username>.github.io/co-van-tu-hoc-360/\`.

## Chức năng trong bản prototype
- Dashboard tổng quan học tập.
- Tạo, đánh dấu hoàn thành và xóa nhiệm vụ.
- Kho môn học và phương pháp tự học.
- Trắc nghiệm mẫu có chấm điểm.
- Cố vấn học tập theo kịch bản mẫu.
- Nhật ký học tập.
- Thống kê thời gian và tiến độ.
- Lưu dữ liệu cục bộ bằng localStorage trên trình duyệt.

## Giới hạn hiện tại
Đây là prototype frontend tĩnh. Chưa có đăng nhập, cơ sở dữ liệu dùng chung, đồng bộ nhiều thiết bị, nội dung học liệu đầy đủ hoặc kết nối mô hình AI/API. Không nhập thông tin nhạy cảm vào bản demo.

## Công nghệ
HTML, CSS và JavaScript thuần; không yêu cầu cài đặt package hay build tool.
