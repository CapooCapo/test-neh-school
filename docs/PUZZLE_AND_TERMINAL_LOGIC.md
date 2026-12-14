# Logic cho ghép mảnh "tệp hỏng" và dòng lệnh

Cập nhật 2026-12-14. Chỉ có hàm và test, chưa có giao diện, chưa gắn vào máy tính của Peter.

## Ghép mảnh: `scripts/computer/jigsaw_logic.gd`

Ý tưởng: người chơi "sửa" một tệp hỏng. Một lưới ký hiệu ngẫu nhiên được cắt thành các mảnh ghép. Cửa sổ có các lỗ trống, mỗi mảnh một lỗ, và các mảnh nằm rời xung quanh. Mảnh chỉ khớp vào khi người chơi thả tay gần đúng lỗ của chính nó (không khớp trong lúc đang kéo). Một số ô trong lưới chứa chữ cái của từ khóa nhưng vẫn vẽ như ký hiệu bình thường; khi mọi mảnh chứa chữ của một từ khóa đã vào đúng chỗ, từ khóa đó sáng lên.

| Hàm | Việc làm |
|---|---|
| `generate(seed, keywords, cols, rows, cell_w, cell_h)` | Sinh câu đố, cùng seed cho cùng kết quả: lưới ký hiệu, vị trí từ khóa, các mảnh và dạng cạnh |
| `piece_of_cell`, `piece_cells`, `keyword_pieces` | Ô thuộc mảnh nào, mảnh có những ô nào, từ khóa nằm trên mảnh nào |
| `revealed_keywords`, `revealed_cells` | Từ khóa (và các ô cần tô sáng) đã lộ ra theo các mảnh đã đặt |
| `is_complete` | Tất cả mảnh đã vào chỗ |
| `hole_origin`, `try_snap`, `nearest_hole` | Vị trí lỗ, kiểm tra thả có khớp không (theo ngưỡng pixel), lỗ gần nhất |
| `scatter(seed, count, area, piece_size)` | Vị trí ngẫu nhiên cho các mảnh rời, tránh chồng lên nhau khi còn chỗ |

Dạng cạnh: ngoài viền là phẳng; mỗi cạnh trong là lồi ở mảnh này và lõm ở mảnh kề, nên hai mảnh kề nhau khớp nhau. Giao diện chỉ cần đọc mảng `edges` (trên, phải, dưới, trái) để vẽ.

Cách ngụy trang làm "sửa tệp" trong terminal: lệnh `repair <tên tệp>` mở cửa sổ lỗi. Phần này thuộc giao diện, chưa làm.

Từ khóa trùng, quá dài so với lưới hoặc không còn chỗ sẽ nằm trong `unplaced`.

Test: `godot --headless --path . --script tools/validate_jigsaw.gd`

## Dòng lệnh: `scripts/computer/command_logic.gd`

Đơn giản, kiểu terminal của Lethal Company: ít lệnh, gõ thoáng, gợi ý mờ phía sau chữ đang gõ, bấm Tab để nhận.

- Không phân biệt hoa thường, gõ tiền tố duy nhất là đủ (`he` chạy `help`). Tiền tố mơ hồ thì liệt kê các lựa chọn. Lệnh lạ thì báo nhẹ nhàng.
- Gợi ý (`ghost`) xếp theo: dòng đã dùng nhiều lần nhất, rồi dùng gần nhất, rồi thứ tự đăng ký. Nên lệnh lặp lại chỉ tốn vài phím và không phải xóa viết lại.
- Đối số (ví dụ tên tệp) khai báo bằng `choices` hoặc `set_choices`, Tab cũng hoàn thành được.
- `cycle` đi qua các gợi ý khi bấm Tab nhiều lần; `history_prev` và `history_next` cho mũi tên lên xuống.
- Chỉ các dòng chạy được mới được ghi nhớ, và ghi theo dạng chuẩn (tên lệnh đầy đủ, một dấu cách).

Đăng ký lệnh: `register(tên, mô tả, Callable nhận mảng đối số và trả chuỗi, các đối số gợi ý)`.

Test: `godot --headless --path . --script tools/validate_command.gd`

## Git

File mới: `scripts/computer/jigsaw_logic.gd`, `scripts/computer/command_logic.gd`, `tools/validate_jigsaw.gd`, `tools/validate_command.gd`, `docs/PUZZLE_AND_TERMINAL_LOGIC.md` và các file `.uid` Godot sinh ra. Commit gợi ý: `feat: jigsaw puzzle and terminal command logic (functions and tests)`.
