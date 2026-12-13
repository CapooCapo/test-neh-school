# Hai module logic độc lập (Vigenère và xử lý ảnh)

Cập nhật 2026-12-13. Chỉ là hàm thuần và test, chưa có giao diện, chưa gắn vào máy tính của Peter. Gắn vào sau.

## Vigenère: `scripts/computer/vigenere_logic.gd`

Khóa là một từ, mỗi chữ cái của khóa dịch một chữ cái của văn bản, khóa lặp lại. Giữ nguyên hoa thường và ký tự khác; ký tự không phải chữ không tốn chữ cái của khóa.

| Hàm | Việc làm |
|---|---|
| `encrypt(text, key)`, `decrypt(text, key)` | Mã hóa và giải mã |
| `index_of_coincidence(text)` | Xác suất hai chữ cái chọn ngẫu nhiên giống nhau: tiếng Anh khoảng 0.067, văn bản đã mã Vigenère thấp hơn |
| `average_ic(letters, length)` | IC trung bình của các cột khi đoán độ dài khóa |
| `estimate_key_length(cipher, max_length)` | Độ dài khóa: chọn độ dài nhỏ nhất có IC gần mức cao nhất |
| `recover_key(cipher, length)` | Từng cột là một mã Caesar, dùng `best_shift` (chi-bình phương) của `cipher_logic.gd` |
| `crack(cipher)` | Làm cả hai bước, trả về `{length, key, plain}` |

Cách phá, để giải thích: nếu đoán đúng độ dài khóa L thì mỗi cột (mỗi chữ thứ L) chỉ bị dịch một số duy nhất, nên còn giữ phân bố chữ cái tiếng Anh. Đoán sai L thì các cột trộn nhiều số dịch nên phẳng hơn. Biết L rồi thì mỗi cột giải như Caesar.

Giới hạn: cần văn bản dài (vài trăm chữ cái cho khóa 6 đến 8 chữ) và là tiếng Anh. Bản Python tương đương tìm đúng 6 khóa thử (độ dài 3 đến 8) trên đoạn 713 chữ cái.

Test: `godot --headless --path . --script tools/validate_vigenere.gd`

## Xử lý ảnh: `scripts/computer/image_logic.gd`

Làm việc trên byte RGB8 (3 byte một điểm ảnh) nên test được không cần scene; cuối file có hàm bọc cho `Image`.

| Hàm | Việc làm |
|---|---|
| `levels(data, black, white, gamma)` | Như thanh kéo điểm đen, điểm trắng và gamma của phần mềm sửa ảnh: kéo giãn vùng tối để chi tiết hiện ra |
| `lsb_plane(data)` | Chỉ hiện bit thấp nhất của mỗi byte: ảnh giấu dữ liệu trông như nhiễu, mặt phẳng này cho thấy quy luật |
| `embed_text(data, text)`, `extract_text(data)` | Giấu và đọc văn bản UTF-8 trong bit thấp nhất. Bố cục: 4 byte độ dài (big endian) rồi nội dung, mỗi bit ảnh một bit dữ liệu |
| `capacity_bytes(data)` | Số byte văn bản chứa được |
| `levels_image`, `lsb_plane_image`, `embed_image`, `extract_image` | Hàm bọc cho `Image` |

Mỗi byte ảnh chỉ đổi tối đa 1 đơn vị, mắt thường không thấy. Nhúng quá dung lượng thì trả về rỗng (hoặc `null` với `embed_image`).

Giới hạn: giấu bit thấp nhất chỉ sống sót với định dạng không nén mất dữ liệu như PNG; lưu JPEG sẽ làm mất. Chưa có giao diện kéo thanh.

Test: `godot --headless --path . --script tools/validate_image.gd`

## Git

File mới: `scripts/computer/vigenere_logic.gd`, `scripts/computer/image_logic.gd`, `tools/validate_vigenere.gd`, `tools/validate_image.gd`, `docs/LOGIC_MODULES.md` và các file `.uid` Godot sinh ra. Commit gợi ý: `feat: vigenere cipher with key recovery, image levels and LSB hiding (logic and tests)`.
