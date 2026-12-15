# Ứng dụng Giải mã (Cipher)

Cập nhật 2026-12-12. Chạy riêng bằng scene demo, chưa gắn vào máy tính của Peter. Nội dung chỉ là placeholder, không phải cốt truyện.

## Là gì

Người chơi nhận một đoạn văn bị dịch chữ cái (mã Caesar) và phải đoán số bước dịch.

- Mỗi lần đổi số, bản giải và biểu đồ tần suất chữ cái đổi theo.
- Cột xanh là tần suất chữ cái của bản giải. Vạch cam là tần suất chữ cái trong tiếng Anh thông thường. Khi cột bám theo vạch thì văn bản đọc được.
- "Độ lệch" là khoảng cách chi-bình phương giữa bản giải và tiếng Anh: càng nhỏ càng giống.
- Nút **Gợi ý** cho biết số bước có độ lệch thấp nhất (thử cả 26 khóa rồi chọn khóa giống tiếng Anh nhất).
- Giải đúng thì app phát tín hiệu `solved(id)`; chưa đặt cờ tiến độ nào.

## Chạy thử

Mở `scenes/cipher_demo.tscn` trong Godot 4.7 và bấm **F6** (không phải F5).

| Phím / thao tác | Tác dụng |
|---|---|
| ← → hoặc A D hoặc lăn chuột | Đổi số bước |
| Bấm nút - và + | Đổi số bước |
| H hoặc nút Gợi ý | Hiện số bước gợi ý |
| Ctrl+W | Đóng cửa sổ (trong demo là thoát) |
| Esc | Thoát demo |

## Kiểm tra

```sh
godot --headless --path . --script tools/validate_cipher.gd
```

Mong đợi: mọi dòng `PASS` và `0 failure(s)`. Phần logic (dịch, đếm chữ, độ lệch, tìm khóa) đã được kiểm tra bằng bản Python tương đương: 104/104 trường hợp đúng. Bản GDScript và giao diện **chưa được chạy trong Godot**, nên nếu có dòng `FAIL` hoặc lỗi cú pháp, hãy gửi nguyên văn dòng đó.

## File

| File | Vai trò |
|---|---|
| `scripts/computer/cipher_logic.gd` | Hàm thuần: dịch, giải, đếm chữ, tần suất, độ lệch, tìm khóa |
| `scripts/computer/app_cipher.gd` | Cửa sổ app, tự vẽ và tự đọc chuột, phím (nút của Godot không nhận chuột bẻ cong trong màn hình CRT) |
| `scripts/computer/cipher_demo.gd`, `scenes/cipher_demo.tscn` | Scene chạy riêng |
| `data/cipher.json` | Đoạn văn mẫu (`plain`) và số bước (`shift`) |
| `tools/validate_cipher.gd` | Kiểm tra logic và thử nhanh app |
| `.gitattributes` | Chuẩn hóa xuống dòng về LF |

## Gắn vào máy tính của Peter

Danh sách `APPS` trong `scripts/computer/computer_os.gd` (nhánh `feat/peter-computer`) đã có sẵn mục `cipher`, nên chỉ cần sửa hai chỗ trong file đó. File này thuộc người làm nhánh đó: báo họ trước khi mở PR.

1. Thêm cạnh dòng `const Terminal := preload(...)`:

```gdscript
const CipherApp := preload("res://scripts/computer/app_cipher.gd")
```

2. Trong `_fill_app`, ngay sau khối `if id == "terminal":` (kết thúc bằng `return`), thêm (thụt lề bằng Tab):

```gdscript
if id == "cipher":
    for side in ["left", "right", "top", "bottom"]:
        body.add_theme_constant_override("margin_" + side, 0)
    var cipher := CipherApp.new()
    cipher.exit_requested.connect(close_app.bind(id))
    body.add_child(cipher)
    return
```

Chưa thử đoạn này trong Godot.

## Hạn chế

- Bảng tần suất là tiếng Anh. Tiếng Việt không dấu có phân bố khác, cần bảng riêng khi có nội dung thật.
- `data/cipher.json` là câu mẫu; văn bản thật phải đủ dài (khoảng 60 chữ cái trở lên) thì phép đếm mới đáng tin.
- Chưa có cờ tiến độ, thùng chứa nhiều câu đố hay lưu trạng thái.
- Giao diện đã xem trong demo; cửa sổ cần cao ít nhất khoảng 460 px thì biểu đồ tần suất mới hiện (cỡ 560x480 trong demo); thấp hơn thì biểu đồ tự ẩn.

## Git

Các file mới (chưa commit): `.gitattributes`, `data/cipher.json`, `docs/CIPHER_APP.md`, `scenes/cipher_demo.tscn`, `scripts/computer/app_cipher.gd`, `scripts/computer/cipher_demo.gd`, `scripts/computer/cipher_logic.gd`, `tools/validate_cipher.gd`. Godot sẽ tự sinh thêm các file `.gd.uid` cho ba script mới và cho validator; commit cả chúng, như các script khác trong dự án.

Thứ tự an toàn:

1. Tạo nhánh `feat/cipher-app`.
2. Trong GitHub Desktop chỉ tick các file mới ở trên (và `.uid` của chúng), commit `feat: cipher app (logic, window, demo, tests)`. Commit `.gitattributes` riêng: `chore: normalize line endings`.
3. Sau đó mới bỏ các thay đổi còn lại (Discard). Làm ngược lại thì "Discard all" xóa luôn các file mới chưa commit.
4. Không commit file `.import`, `.vscode/`, hay `project.godot` chỉ đổi xuống dòng.
