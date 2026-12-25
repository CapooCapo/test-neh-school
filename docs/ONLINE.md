# Chơi mạng & Cửa hàng trực tuyến (NEH School Online)

Hai mục **Chơi mạng** và **Cửa hàng** ở menu chính nối tới hệ thống online thật trên AWS:
tài khoản/ví/tiến trình/skin đi qua backend serverless (Cognito + API Gateway HTTP/WS + Lambda +
DynamoDB + Step Functions + EventBridge + S3/CloudFront + WAF), còn **sảnh chờ và màn chơi
chung** chạy trên một **máy chủ Godot headless (EC2)** — xem repo hạ tầng
[`Hazhaz1412/neh-school-cloud`](https://github.com/Hazhaz1412/neh-school-cloud).

- API/show-tech: `https://neh.astrialtech.com`
- Máy chủ game Godot: `13.215.43.186:7777` (UDP, ENet) — địa chỉ lấy động từ `GET /api/server`
- Đổi API: biến môi trường `NEH_CLOUD_API` hoặc `user://neh_cloud.cfg` (`[cloud] api_base=...`)
- Đổi máy chủ game: `NEH_GAME_SERVER=host[:port]` hoặc `user://neh_cloud.cfg` (`[cloud] game_server=...`)

## Có gì trong game

| Mục | File | Việc nó làm |
| --- | --- | --- |
| Tài khoản + tiệm | `scripts/online/neh_cloud.gd` | Tự tạo tài khoản khách (`hocsinh_xxxxx`) rồi đăng nhập Cognito, gọi API (ví, tiệm, mua qua Step Functions, lưu mây, xếp hạng, đổi tên, mặc skin), mở WebSocket. Không nối được thì mọi lời gọi trả lỗi êm, game vẫn chơi offline bình thường. |
| Giao diện online | `scripts/online/online_panel.gd` | Một thẻ toàn màn hình: **CHƠI MẠNG · SẢNH CHỜ** (tạo phòng, tìm phòng, vào bằng mã, copy mã, sẵn sàng, bắt đầu, chat phòng, đổi tên, xem trước nhân vật 3D) và **Cửa hàng** (đồ + danh mục skin, mua, mặc). |
| Sảnh + trận mạng | `scripts/net/net_client.gd`, `net_rpc.gd`, `server_boot.gd`, `server_match.gd`, `net_puppet.gd`, `online_play.gd`, `net_avatar.gd` | Client ENet tới máy chủ game; server giữ phòng, xác thực token bằng `/api/me`, chạy mô phỏng trận và gửi trạng thái; client gửi vị trí/trạng thái và vẽ bác bảo vệ + đồng đội từ snapshot. |
| Nhân vật/skin | `scripts/online/skins.gd` | 7 trang phục: mặc định miễn phí + 6 món mua ở tiệm (120–240$), mỗi món map sang một nhân vật Rocketbox và hiện trong sảnh, dưới tên người chơi trong trận. |
| Vào màn | `scripts/main_menu.gd` | "Chơi mạng" → sảnh chờ; "Cửa hàng" → tiệm; trong Chọn chương cũng có "Chơi mạng (sảnh chờ)". |
| Trong trận | `scripts/world.gd`, `hunt_team.gd`, `hunt_director.gd`, `survival_director.gd` | Chế độ `online` server/client: server dựng cảnh trường thật ở chế độ headless và dùng lại nguyên luật của `hunt_team`/`guard_hunter`; client điều khiển nhân vật bình thường, bác bảo vệ và đồng đội là hình ảnh do server dẫn. |

## Chơi thế nào

1. Menu chính → **Chơi mạng** (hoặc Chọn chương → *Chơi mạng (sảnh chờ)*). Game đăng nhập bằng tài khoản khách Cognito, hỏi `GET /api/server`; nếu máy EC2 đang tắt thì gọi `POST /api/server/wake` (cần khoảng 15–40 giây để máy khởi động lại) rồi tự kết nối lại.
2. Trong **sảnh chờ**: bấm **TẠO PHÒNG MỚI** → nhận mã 4 ký tự, gửi mã cho bạn; bạn bấm **VÀO BẰNG MÃ** hoặc **TÌM PHÒNG**. Tối đa 4 người/phòng (server cho tới 8).
3. Cả phòng bấm **SẴN SÀNG**, chủ phòng bấm **BẮT ĐẦU**. Mọi người cùng vào `scenes/school_runtime.tscn` chế độ online.
4. Trong trận: điều khiển như chơi đơn. **Bác bảo vệ là thật trên server** — thấy tiếng động/đèn pin/người là đuổi, tóm, lôi vào phòng giam 101/108/1101/1105. Bị tóm: bấm A/D luân phiên để vùng thoát; bị nhốt: đồng đội đứng ngoài cửa giữ **E** 3 giây để mở khóa. Trụ tới 06:00 để thắng; cả nhóm bị bắt cùng lúc là thua.
5. Server và client gửi trạng thái cho nhau 20 lần/giây. Những gì được đồng bộ:
   - **Bác bảo vệ:** vị trí, hướng, animation, đang làm gì và đang đuổi ai. Client tự phát tiếng chân, còi, tiếng lục tủ và nhịp tim theo đó.
   - **Người chơi:** vị trí, trạng thái, mạng, thanh vùng vẫy, đèn pin, và đang trốn ở chỗ nào. Bác lục tủ trên server lôi được người trốn ra nếu họ không nín thở; chỗ có người trốn thì người khác không chui vào được.
   - **Trường:** cửa mở/đóng (một bit mỗi cửa), đồ nhặt được (một bit mỗi món), chuông báo động, đồng hồ, tiến độ mở khóa phòng giam.
   - Tiếng động, mở cửa, nhặt đồ và phím vùng vẫy gửi thành sự kiện riêng. Server kiểm tra lại: cửa phải ở gần, A/D phải luân phiên, tiếng động có giới hạn bán kính.
   - Lúc bị lôi đi hoặc vừa bị nhốt, vị trí do server quyết định. Mất kết nối thì hiện màn báo và quay về sảnh.

## Cửa hàng & skin

- `GET /api/shop` trả 18 món: 12 đồ dùng trong trận (kinds battery/medicine/…, đã seed) và 6 **skin** (`kind: "skin"`): `skin-hoc-tro` 120$, `skin-lop-truong` 140$, `skin-phong-vien` 160$, `skin-giao-vien` 200$, `skin-thay-giao` 200$, `skin-tham-tu` 240$. Mặc định `skin-mac-dinh` miễn phí.
- Mua: `POST /api/shop/buy` → Step Functions `neh-checkout` (giữ kho → trừ tiền → cấp đồ → COMPLETED/FAILED). Tiền lấy từ ví trong DynamoDB `neh-players` (khởi đầu 300$).
- Mặc: `POST /api/me/equip {itemId}` — chỉ món `kind: "skin"` và phải có trong `neh-inventory` (trừ mặc định). Trạng thái lưu ở `players.equippedSkin`, `GET /api/me` trả về.
- Đổi tên: `POST /api/me/profile {name}` (2–24 ký tự) → tên hiện trong sảnh, trên đầu nhân vật với đồng đội.
- Skin đang mặc hiện trên nhân vật 3D ở sảnh/cửa hàng (góc phải) và trên avatar của bạn trong mắt đồng đội trong trận.
- Mua trên web: NEH School Store `store-nehschool.com` trong trình duyệt Cú Đêm (tìm "skin" trên Gaaglu). Cùng ví, cùng tài khoản: hub hỏi game (`store_*` qua `/game`), game gọi `load_shop` / `buy` / `equip_skin` / `list_orders` (`scripts/online/store_link.gd`). Cần game đang ở trong một chương (menu chính không nối hub).
- Giao hàng: đơn trên web thành một hộp (`scripts/online/store_deliveries.gd`, `user://store_deliveries.cfg`). 8 giây sau shipper Siêu Siêu Tốc mang tới (`store_delivery.gd`): ở nhà thì gõ cửa và đứng ở cửa chính, ngoài phố thì đi bộ tới chỗ Peter; E để nhận. Skin trong hộp chưa nhận thì không mặc được (web, tủ đồ, Cửa hàng trong game đều hiện "Đang giao"). Ở trường ban đêm thì hộp chờ tới lần sau Peter ở nhà hoặc ngoài phố.
- Tủ đồ trong phòng ngủ Peter (`scripts/home/wardrobe.gd`, cái tủ cạnh tường phía đông): danh sách mọi skin, xem 3D, mặc skin đã có.
- Skin cũng mặc lên Peter khi lái xe ở thị trấn (góc nhìn thứ ba, `town_world._seat_rider`): skin vừa mặc được nhớ ở máy (`skins.gd` `worn()`/`remember()`, `user://worn_skin.cfg`) ở mọi chỗ mặc (store, tủ đồ, Cửa hàng trong game); đổi skin lúc đang ở phố thì người lái thay đồ ngay. Chưa mặc skin nào thì giữ dáng Peter cũ (`Male_Adult_06`). Đồ Noel dùng chung cho `humanoid_model.gd` và `town_person.gd` qua `scripts/skin_costume.gd`. Chế độ thử (`NEH_STORE_DEMO=1`) dùng file riêng `worn_skin_demo.cfg`, `store_deliveries_demo.cfg`.
- Skin nhân vật mới phía game (`skins.gd`): `skin-bo-to` (Male_Adult_08), `skin-bac-bao-ve` (Security_Male_01), `skin-ong-gia-noel` (Male_Adult_14 mặc đồ Noel). Cloud chưa bán: thêm từ `docs/store_character_skins.json` vào seeds của neh-school-cloud.

## Máy chủ game (EC2)

- Terraform `game_server.tf` tạo 1 EC2 `t3.small` (x86_64, AL2023, 20 GB gp3) + Elastic IP `13.215.43.186` + security group mở UDP 7777 + IAM role SSM + bucket S3 `neh-school-game-artifacts-227281812960` chứa bản build.
- `scripts/deploy_server.sh` (bên `neh-school-cloud`) đóng gói `build/server/`, đẩy lên S3 và qua **SSM** (không mở cổng SSH) chạy `neh-fetch.sh force` + `systemctl restart neh-server`.
- Systemd `neh-server` chạy `NEH-School-Server.x86_64 --headless -- --server --port=7777`; service tự tải bản build từ S3 khi máy vừa bật.
- Máy tự **tắt sau 5 phút không có ai kết nối** (`/var/lib/neh-server/idle` do server ghi, timer `neh-idle.timer`; `poweroff` → stop vì `InstanceInitiatedShutdownBehavior=stop`). Mở lại bằng `POST /api/server/wake` (cần JWT, Lambda `api-server`) — game chỉ gọi khi người đầu tiên bấm tạo/tìm/vào phòng trong sảnh, rồi tự kết nối lại.
- Mỗi máy chủ chạy **một trận cùng lúc** (phòng khác bấm Bắt đầu sẽ nhận thông báo "Máy chủ đang có trận khác"). Server nằm trong 1 process ~440 MB RAM, tải cảnh trường headless mất ~10–20 giây.
- Đăng nhập server: client gửi access token Cognito; server gọi `GET {API}/api/me` để lấy tên + skin + đồ sở hữu. Không có khoá AWS nào trong game server.

## Kiểm tra

```sh
# 1. Client Godot với cloud thật: mua, skin mặc định, đổi tên, chặn skin chưa mua, /api/server, lưu mây, xếp hạng, phòng serverless
godot --headless --path . --script tools/validate_cloud.gd

# 2. Hai client Godot headless thật + máy chủ game headless: sảnh (tạo/vào bằng mã/sẵn sàng/bắt đầu),
#    vào trận, đồng bộ vị trí + bác bảo vệ + đồng hồ, bị bắt → nhốt → đồng đội cứu
godot --headless --path . --script tools/validate_online_play.gd
#    Kiểm tra với máy chủ EC2 thật:
NEH_ONLINE_HOST=13.215.43.186 NEH_ONLINE_PORT=7777 godot --headless --path . --script tools/validate_online_play.gd

# 3. Chỉ chạy trên máy, không đụng AWS: phía server, phía client, và một trận thật qua ENet
godot --headless --path . --fixed-fps 60 --script tools/validate_online_server.gd
godot --headless --path . --fixed-fps 60 --script tools/validate_online_client.gd
godot --headless --path . --script tools/validate_online_local.gd

# 4. Chụp ảnh giao diện (cần display): docs/online-shop.png, online-shop-skins.png, online-lobby.png, online-room.png
DISPLAY=:0 godot --path . --script tools/capture_online.gd --resolution 1600x900
```

Bên `neh-school-cloud`: `node backend/tools/smoke.mjs` kiểm tra cả API skin/equip/profile, `/api/server`, và `NEH_ONLINE_HOST=... godot ... validate_online_play.gd` kiểm tra trận thật trên EC2.

## Bảo mật / giới hạn

- Access token Cognito (60 phút) và tài khoản khách nằm trong `user://neh_cloud.cfg`; không có khoá AWS trong game.
- Kênh ENet (UDP 7777) chưa mã hoá từng gói — dùng cho game sinh viên/demo, đừng gửi dữ liệu nhạy cảm. Có thể bọc DTLS hoặc chuyển sang WebSocket TLS sau.
- Server tin vị trí client gửi (client-authoritative movement) nhưng **luật bắt/nhốt/cứu/đồng hồ do server quyết định**; client không tự cứu được mình.
- `/api/server` công khai (trạng thái + địa chỉ), `POST /api/server/wake` cần đăng nhập Cognito và có throttle của API Gateway.
- Không gửi dữ liệu nào khi người chơi không mở hai mục online này.
