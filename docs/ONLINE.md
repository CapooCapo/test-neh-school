# Chơi mạng & Cửa hàng trực tuyến (NEH School Online)

Hai mục **Chơi mạng** và **Cửa hàng** ở menu chính giờ nối tới backend serverless trên AWS
(Cognito + API Gateway HTTP/WebSocket + Lambda + DynamoDB + Step Functions + EventBridge + S3/CloudFront + WAF).
Mã hạ tầng (Terraform) và backend nằm ở repo riêng:
[`Hazhaz1412/neh-school-cloud`](https://github.com/Hazhaz1412/neh-school-cloud).

Backend đang chạy tại `https://d1wjup3gcbd6an.cloudfront.net` (CloudFront). Đổi địa chỉ bằng biến môi trường
`NEH_CLOUD_API` hoặc file `user://neh_cloud.cfg` (mục `[cloud] api_base=...`).

## Trong game

| Mục | File | Việc nó làm |
| --- | --- | --- |
| Client | `scripts/online/neh_cloud.gd` | Đọc `config.js` của máy chủ, tự tạo tài khoản khách (`hocsinh_xxxxx`) rồi đăng nhập Cognito (`SignUp` + `USER_PASSWORD_AUTH`), gọi API, mở WebSocket có token. Không nối được thì mọi lời gọi trả lỗi êm, game vẫn chơi offline bình thường. |
| Giao diện | `scripts/online/online_panel.gd` | Thẻ toàn màn hình (cùng kiểu thẻ Cài đặt): **Cửa hàng** (danh mục, giá, hàng xoay vòng, mua → poll đơn Step Functions) và **Chơi mạng** (tạo phòng, tìm phòng, vào bằng mã, danh sách thành viên, sẵn sàng, bắt đầu, chat phòng). |
| Menu | `scripts/main_menu.gd` | "Chơi mạng" → `_open_online("lobby")`, "Cửa hàng" → `_open_online("shop")`. |

- **Cửa hàng**: `POST /api/shop/buy` tạo đơn `PENDING` rồi Step Functions `neh-checkout` giữ kho → trừ tiền →
  cấp đồ → hoàn tất đơn → phát EventBridge. Thiếu tiền/hết hàng thì đơn `FAILED` kèm `failReason`, ví không đổi.
  WebSocket báo `{type:"order"}` khi đơn xong.
- **Chơi mạng**: phòng 4 người (tối đa 8), mã 4 ký tự; chủ phòng bấm Bắt đầu (`OPEN → PLAYING`); chat phòng đi
  qua WebSocket action `room_chat`. Hiện là **sảnh phòng + chat** — phần vào trận co-op thật vẫn là việc gameplay
  tiếp theo, backend đã sẵn sàng (trạng thái phòng `PLAYING` + sự kiện `started`).
- Điểm/xếp hạng và lưu tiến trình mây đã có trong client (`submit_score`, `fetch_leaderboard`, `save_progress`,
  `load_progress`) để nối vào vòng chơi sau.

## Kiểm tra

```sh
# 1. Client Godot chạy thật với cloud thật: đăng nhập, chat WS, mua hàng, mua thiếu tiền, lưu mây,
#    xếp hạng, phòng (tạo → sẵn sàng → bắt đầu → chat phòng → rời).
godot --headless --path . --script tools/validate_cloud.gd

# 2. Chụp ảnh 3 màn hình online (cần display): docs/online-shop.png, online-lobby.png, online-room.png
godot --path . --script tools/capture_online.gd --resolution 1600x900
```

`validate_cloud.gd` cần mạng; đặt `NEH_CLOUD_API` nếu trỏ sang bản triển khai khác. Tài khoản khách được
tạo ngẫu nhiên mỗi lần chạy máy mới và lưu ở `user://neh_cloud.cfg`.

## Bảo mật

- Token Cognito (access token 60 phút) nằm trong `user://neh_cloud.cfg` cạnh tài khoản khách tự sinh; không có
  khoá AWS nào trong game.
- Không gửi dữ liệu nào khi người chơi không mở hai mục online này.
