# Máy tính của Peter: ghi chú bàn giao

Cập nhật 2026-11-29. Nhánh `feat/peter-computer` trên fork `LanCheis/test-neh-school`.
Ghi chú làm việc cá nhân; xóa file này khỏi nhánh trước khi mở PR vào repo chung.

## Bối cảnh

- Việc do phh0607 giao: một minigame/tính năng thể hiện kỹ thuật, làm riêng, không chặn tiến độ người khác.
- Hướng đã chốt: một "hệ điều hành" trong game, ở bàn học phòng ngủ (scene nhà), để phân tích manh mối:
  Terminal, minigame giải mã/phục hồi, hộp thư.
- Cốt truyện đang được nhóm viết lại: nội dung chỉ là placeholder đọc từ `data/computer.json`.
  Không tự viết thêm truyện.
- Hiện **chạy riêng** (demo scene), **chưa gắn vào nhà**. Chỉ gắn khi được yêu cầu.

## Chạy và kiểm tra

- Editor: mở `scenes/computer_demo.tscn`, bấm **F6** (không phải F5).
- Dòng lệnh: `E:\Godot_v4.7.2-stable_win64.exe --path . scenes/computer_demo.tscn`
- Test (46 check, phải 0 failure):
  `godot --headless --path . --script tools/validate_computer.gd`
- Chụp ảnh (cần màn hình):
  `godot --path . --script tools/capture_computer.gd --resolution 1600x900 -- <thư mục>`.
  Ra các ảnh power-line, power-open, desktop, windows, menu, terminal, flat.

Điều khiển:

| Phím / thao tác | Tác dụng |
|---|---|
| Nhấp đúp icon | Mở app |
| Kéo thanh tiêu đề | Di chuyển cửa sổ |
| Nhấp đúp thanh tiêu đề | Phóng to |
| Nút – □ × | Thu nhỏ, phóng to, đóng |
| Nút trên taskbar | Ẩn/hiện cửa sổ |
| Bắt đầu → Tắt máy | Tắt máy |
| Esc | Đóng menu nếu đang mở, không thì tắt máy |
| F3 (debug) | Bật/tắt hiệu ứng màn hình (cong, scanline, viền tối) |
| E (chỉ trong demo) | Bật lại máy |
| Esc khi máy tắt | Thoát demo |

## Cấu trúc

| File | Vai trò |
|---|---|
| `scripts/computer/computer_os.gd` | Gốc: SubViewport + shader CRT, bật/tắt máy, bẻ chuột theo kính cong, desktop, taskbar, menu Bắt đầu, quản lý cửa sổ, focus phím, F3. API: `open()`, `close()`, `is_open()`, signal `closed`, `open_app(id)`, `close_app(id)`, `app_in(window)`, `set_crt()`, `toggle_crt()`. |
| `scripts/computer/os_window.gd` | Cửa sổ: khung xanh, thanh tiêu đề (`TitleBar`), – □ ×, kéo, phóng to; nội dung app nằm trong `body`. |
| `scripts/computer/os_button.gd` | Nút tự vẽ: close/minimise/maximise/task/start/menu/power. |
| `scripts/computer/xp_skin.gd` | Màu, gradient bo góc, font đậm/nghiêng, hình icon app (`glyph`). |
| `scripts/computer/app_terminal.gd` | Terminal đen trắng tự vẽ chữ (font đơn cách hệ thống), tự đọc phím. |
| `scripts/computer/virtual_fs.gd` | Ổ đĩa ảo trong bộ nhớ, đọc `data/computer.json`. |
| `scripts/computer/computer_demo.gd` + `scenes/computer_demo.tscn` | Scene demo. |
| `assets/materials/crt_screen.gdshader` | Shader màn hình: `power` 0→1 (hiệu ứng bật máy), `crt` 0 = phẳng sạch, `curve`. |
| `data/computer.json` | `folders` + `files` (`path`, `body`), hiện toàn placeholder. |

Lệnh Terminal: `help ls [-a] cd pwd cat echo history whoami date clear exit`.
Phím: Tab tự điền, ↑/↓ gọi lại lệnh, Ctrl+L xóa màn hình, Ctrl+C bỏ dòng, lăn chuột hoặc PageUp/PageDown để cuộn.

## Bẫy kỹ thuật đã gặp

- **Button của Godot trong SubViewport không bấm được.** Nó kiểm tra vị trí chuột thật, không phải sự kiện đã bẻ cong.
  → Mọi nút trên desktop dùng `os_button.gd`. Hover lấy từ `OsButton.pointer` (static), do `computer_os` cập nhật.
- **Chuột theo kính cong.** `SubViewportContainer` để `mouse_filter = IGNORE`. `computer_os._gui_input` bẻ vị trí
  bằng `screen_to_desktop()` (cùng công thức với shader) rồi `viewport.push_input()`. Chiều ngược lại
  `desktop_to_screen()` lặp 8 lần; test dùng nó để bấm đúng chỗ được vẽ.
- Raise cửa sổ khi bấm do `computer_os._press_at()` xử lý, không phải từng cửa sổ.
- `get_shader_parameter` trả `null` nếu uniform còn giá trị mặc định, nên giữ `CURVE` và `crt_amount` trong GDScript.
- Hàm phụ trong canvas_item shader không dùng được `TEXTURE`; phải lấy mẫu ngay trong `fragment()`.
- Tên hằng `Skin`, `Window` trùng class có sẵn; dùng `Xp`, `OsWindow`.
- Phím đến SubViewport qua container; focus đặt vào app của cửa sổ trên cùng (`take_focus()`), không có thì release.
- Test headless: frame chạy rất nhanh, phải chờ `not os.busy` trước khi bấm (tween bật máy 0.75s).
  Root headless là 64x64, nên quy đổi qua `root.get_final_transform()`.
- **PowerShell 5.1:** `Get-Content`/`Set-Content` không mặc định UTF-8 và làm hỏng dấu tiếng Việt.
  Sửa file bằng editor, hoặc `[IO.File]` với UTF8 rõ ràng. Không có Python trên máy cũ.
- Godot không có trong PATH: `E:\Godot_v4.7.2-stable_win64.exe`.

## Việc tiếp theo (theo kế hoạch)

1. ~~Khung: desktop, cửa sổ, CRT~~ (xong, kèm giao diện kiểu XP và F3).
2. Terminal: ~~lệnh cơ bản trên ổ ảo~~ (xong). Còn: `os_state.gd` (cờ tiến độ, lưu `user://computer.cfg`),
   tệp/thư bị khóa theo cờ (`requires`/`sets` trong JSON), các lệnh `open`, `mount`, `decrypt`.
3. **Phục hồi ảnh (phần trình diễn chính):** `app_recover.gd` + `recover.gdshader`. Ảnh hỏng (lệch dòng, lệch kênh RGB,
   khối vỡ, nhiễu); người chơi vặn 3–4 núm, đúng hết thì ảnh rõ và đặt cờ.
4. Thư (`app_mail.gd`, thư mở theo cờ, tệp đính kèm mở trong app khác) và Giải mã (`app_cipher.gd`).
5. Gắn vào nhà: E ở bàn học (`home_story.gd` `_desk()`), thêm vào `home_world._build_hud()`, chặn tương tác khi máy mở,
   hiển thị SubViewport trên màn hình 3D, tween camera, âm thanh CC0 (ghi vào `ASSETS.md`).
6. Mở rộng test và ảnh chụp.

Lưu ý khi gắn vào nhà: `_desk()` khóa player và hiện chuột, gọi `world.computer.open()`. Khi máy `closed` thì trả
điều khiển. `blocking()` tính thêm `computer.is_open()`.

## Quy ước

- Thế giới hư cấu, điều tra, không kinh dị; không dùng thương hiệu thật (giao diện chỉ *giống phong cách*,
  không logo hay tên hệ điều hành thật). Không đụng file thật của người chơi.
- Commit theo kiểu `feat: ...` / `fix: ...`, tên người commit là chủ repo, không thêm dòng đồng tác giả.
- Không commit các file `*.import` mà Godot tự import lại (đổi xuống dòng, đổi nén), `.vscode/`,
  hoặc `project.godot` khi chỉ đổi xuống dòng.

## Git

- `origin` = `Hazhaz1412/test-neh-school` (repo chung, tài khoản LanCheis không có quyền push).
- `fork` = `LanCheis/test-neh-school`: push nhánh lên đây, rồi mở PR vào `Hazhaz1412/test-neh-school:main`.
- Máy mới:
  ```sh
  git clone https://github.com/LanCheis/test-neh-school.git
  cd test-neh-school
  git remote add upstream https://github.com/Hazhaz1412/test-neh-school.git
  git switch feat/peter-computer
  ```
  (Trên máy mới, fork là `origin` và repo chung là `upstream`.)
- Chưa commit trên máy cũ (cố ý): ~940 `*.import`, `project.godot` (xuống dòng), `.vscode/`.
