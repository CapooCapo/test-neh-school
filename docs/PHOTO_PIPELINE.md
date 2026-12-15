# Chuỗi "giấy rách, ảnh chụp, quét, giải mã"

Cập nhật 2026-12-14. Hiện chỉ có phần hàm (logic) và test. Chưa có giao diện, chưa có app camera trên điện thoại, chưa gắn vào máy tính của Peter.

## Luồng người chơi

1. **Gom** các mảnh giấy rách rải trong thế giới (mỗi mảnh là một mảnh của `jigsaw_logic.gd`).
2. **Ghép** các mảnh lại thành tờ giấy hoàn chỉnh (ghép mảnh, thả mảnh gần đúng lỗ thì khớp).
3. **Chụp** tờ giấy bằng điện thoại. Ảnh phải có cảm giác ảnh điện thoại (tối góc, hạt nhiễu, hơi ngả màu).
4. **Gửi** ảnh từ điện thoại lên máy tính.
5. **Quét** trên máy tính: tự tìm tờ giấy trong ảnh, cắt ra, kéo giãn độ tương phản cho nét mực mờ hiện rõ.
6. **Đọc gợi ý** trên bản quét (ví dụ khóa của mật mã) rồi dùng nó trong app Giải mã.

## Phần hàm: `scripts/computer/photo_logic.gd`

| Bước | Hàm | Việc làm |
|---|---|---|
| Chụp | `coverage(subject, frame)` | Phần tờ giấy nằm trong khung ngắm, 0 đến 1 |
| Chụp | `photo_quality(coverage, tilt_deg, shake)` | Điểm ảnh 0 đến 1, ba yếu tố nhân với nhau nên một yếu tố tệ là đủ để hỏng |
| Chụp | `scan_verdict(quality)` | Máy tính nói gì: đạt, hơi mờ (chữ có thể sót), hay chụp lại |
| Chụp | `phone_filter(data, w, h, seed, ...)` | Tối góc, ngả màu, nhiễu hạt, cùng seed cho cùng ảnh |
| Ghép | `blit(canvas, ..., piece, ..., x, y)` | Dán ảnh các mảnh đã ghép lên một tờ giấy |
| Quét | `to_gray`, `otsu_threshold`, `bright_bounds`, `crop` | Xám, tìm ngưỡng tách tờ giấy sáng khỏi nền tối (phương pháp Otsu), hộp bao của vùng sáng, cắt |
| Quét | `percentile_levels` rồi `levels` của `image_logic.gd` | Kéo giãn tương phản theo phân vị 2 và 98 |
| Quét | `scan(photo, w, h)` | Làm cả chuỗi quét trên, trả về `{ok, rect, width, height, data}` |
| Thẳng hóa | `warp_quad(data, w, h, 4 góc, out_w, out_h)` | Cắt một tứ giác nghiêng và kéo thành hình chữ nhật (nội suy song tuyến, đúng cho độ nghiêng nhẹ) |
| Độ nét | `laplacian_variance`, `box_blur_gray` | Đo độ mờ của ảnh |

## Lưu ý thiết kế quan trọng

Chụp, lọc và biến đổi đều làm thay đổi mọi byte, nên **dữ liệu giấu trong bit thấp nhất** (`embed_text` của `image_logic.gd`) **không sống sót** qua chuỗi này. Gợi ý phải **nhìn thấy được trên tờ giấy** (ví dụ khóa viết bằng mực mờ), bản quét giúp đọc rõ. Phần LSB vẫn dùng được ở chỗ khác (ảnh gốc mở thẳng trên máy tính, không qua chụp).

## Chưa làm (phần giao diện, nối dây)

- App Camera trên điện thoại (`scripts/home/phone/`, cạnh Fake và Tili): chụp khung hình bằng một `SubViewport`, tính `coverage` và `photo_quality`, rồi gọi `phone_filter`.
- Kho ảnh dùng chung giữa điện thoại và máy tính (trong bộ nhớ, không đụng tệp thật), cùng nút gửi.
- App Quét trên máy tính: gọi `scan`, hiện kết quả và `scan_verdict`.
- Camera đã có sẵn trong game là vật phẩm bằng chứng ở phòng B-302 (`camera_flash.gd`, `camera_viewfinder.gd`); chuỗi này là cái mới trên điện thoại, không thay thế nó.

Test: `godot --headless --path . --script tools/validate_photo.gd`

## Git

File mới: `scripts/computer/photo_logic.gd`, `tools/validate_photo.gd`, `docs/PHOTO_PIPELINE.md` và các file `.uid` Godot sinh ra. Commit gợi ý: `feat: photo pipeline logic (quality, phone filter, scan, warp)`.
