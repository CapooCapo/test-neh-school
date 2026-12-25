# NEH Hub

Trình duyệt giả "Cú Đêm", web stack local và kết nối với game.

```sh
cd hub
npm install
npm start            # chỉ trình duyệt; mở game riêng bằng F5 trong Godot
npm run start:game   # trình duyệt + tự chạy game
npm run web          # chỉ web stack, cổng 5173, không cần Electron
node test/game_link.js   # kiểm tra Godot thật với web stack thật
node test/webs.js        # các trang giả qua HTTP thật
node test/desktop.js     # lối tắt desktop, trong HOME tạm
```

- `main.js`: cửa sổ, tab, chặn request tới tên miền giả rồi chuyển vào web stack.
- `shell/`: giao diện trình duyệt.
- `web/server.js`: web stack và WebSocket `/game`, gắn với `127.0.0.1`, cần token.
- `web/sites.js`: Gaaglu (tìm kiếm, trộn kết quả thật với trang giả) và danh sách tên miền giả.
- `web/news.js`, `web/news-data.js`: ba tờ báo hư cấu, hiện chỉ có tin đời thường làm nền; mọi bài được tìm qua Gaaglu.
- `web/social.js` (Làng Ta, `langta.vn`) và `web/soichi.js` (Sợi Chỉ, `soichi.vn`): mạng xã hội hư cấu. Bài đăng ở `../data/social_posts.json` (dùng chung với app Fake trong game) và `../data/soichi_posts.json`, đang trống chờ cốt truyện mới.
- `web/school.js`: website Trường THPT NEH (`thptneh.edu.vn`), dừng ở cuối năm 2009.
- `web/store.js`: NEH School Store (`store-nehschool.com`), trang bán hàng kiểu Shopify cho NEH School Online: trang chủ, bộ sưu tập (Trang phục, Nhân vật, Đồ dùng, Giảm giá; sắp xếp), trang sản phẩm, giỏ hàng (cookie `gio`), thanh toán bằng ví, trang cảm ơn, tài khoản (tủ đồ, đơn hàng), tìm kiếm, trang Về trò chơi. Hub không giữ tài khoản: mỗi trang hỏi game qua `/game`, game gọi tiệm cloud bằng tài khoản khách của người chơi (`../scripts/online/store_link.gd`). Không có game thì vẫn xem hàng (danh mục công khai `GET /api/shop`, tắt bằng `NEH_STORE_NO_NET=1`), mua thì cần game ở trong một chương. Chỉ phục vụ qua Cú Đêm (cần `x-fake-host`); mọi POST chuyển hướng (303) để tải lại không mua lần nữa. Hàng đã mua tới bằng shipper trong game, nhận hộp rồi mới mặc được (`../scripts/online/store_delivery.gd`). Skin chưa có trên cloud (Bơ Tồ, Bác bảo vệ, Ông già Noel) hiện "Sắp mở bán"; seed ở `../docs/store_character_skins.json`.
- `web/baboc.js`: Baboc (`baboc.com`), mạng xã hội hư cấu người chơi đăng bài được: bảng tin, trang cá nhân `/peter`, trang bài viết, tìm kiếm; đăng, thích, bình luận, xóa bài của mình qua WebSocket, mọi tab Baboc cập nhật tức thì. **Bạn bè** (`/ban-be`): người trong game (`../data/baboc_people.json`; nhóm bạn là bạn sẵn, lời mời người khác chờ game chấp nhận) và người chơi thật đã theo dõi. **Tin nhắn** (`/tin-nhan`): với nhân vật (tin gửi vào game, họ chỉ trả lời khi cốt truyện viết) và phòng **Sân trường NEH** = chat chung của cloud qua game (`chat_load`/`chat_send`, `chat_in`). **Trò chơi** (`/tro-choi`, `web/baboc_games.js`): Xếp Gạch, Cú Vượt Cột, Rắn Săn Mồi (tên và hình tự làm), kỷ lục, chia sẻ lên bảng tin. **Reels** (`/reels`, `web/baboc_reels.js`): video dọc người chơi tự làm — quay ván minigame (MediaRecorder trên canvas, tối đa 60 giây) hoặc tải video lên (tối đa 30 MB, `POST /reels/tai-len` kèm token); lưu ở `~/.config/neh-school/baboc_reels/`. Reels của cốt truyện ở `../data/baboc_reels.json` (trống). Trang nối thẳng `ws://127.0.0.1:<cổng hub>/baboc?token=…` (bộ chặn tên miền giả của Cú Đêm không chuyển được WebSocket); hub chỉ nhận Origin `https://baboc.com` với token của lần chạy, token chỉ có trong trang phục vụ qua Cú Đêm. Bài người chơi lưu ở `~/.config/neh-school/baboc.json` (`NEH_BABOC_FILE`), chỉ hiện lại cho chính họ. Bài của câu chuyện ở `../data/baboc_posts.json` (đang trống). Bài có ý tự hại thì hiện số tổng đài thật cho người viết.
- `web/registry.js`: cổng dữ liệu dân cư hư cấu của tỉnh Hải Lâm (`dancu.hailam.gov.vn`). Những gì người chơi nhập chỉ được so sánh rồi bỏ, không lưu, không ghi log.
- `profiles.js`: tài khoản đang đăng nhập (Peter), theme giao diện và câu suy nghĩ khi ghé trang thật.
- `web/phone.js`, `web/phone-page.*`: kênh ghép điện thoại qua LAN.
- `desktop.js`: lối tắt Gaaglu và ghi chú trên desktop, chỉ khi người chơi đồng ý trong game; `npm run remove-desktop` để gỡ.
- `realweb.js`: đọc kết quả tìm kiếm thật bằng cửa sổ ẩn (DuckDuckGo HTML).
- `../scripts/arg_bridge.gd`: phía game; đọc `~/.config/neh-school/hub.json` để tìm hub.

Giao thức: game gửi `{type:"state", evidence:[...], stage:"..."}` và `{type:"install_gaaglu", consent:true}`; hub gửi `{type:"door_bang"}`, `{type:"phone", on}` khi điện thoại ghép hoặc rời, `{type:"phone_input", ...}` cho dữ liệu từ điện thoại, `{type:"contact", id}` khi người chơi nhắn một liên hệ trên Sợi Chỉ. Baboc: game gửi `{type:"baboc_post", author, text}`, `{type:"baboc_reply", from, text}`, `{type:"baboc_friend", handle, accept}`, `{type:"chat_in", id, name, text, ts}`; hub báo `baboc_posted`, `baboc_chat {to, text}`, `baboc_friend_request {handle}` và hỏi `chat_load` / `chat_send` (trả lời bằng `store_reply`). Cửa hàng: hub gửi `{type:"store_catalog"|"store_buy"|"store_checkout"|"store_equip"|"store_orders", id, itemId?, qty?, lines?}`, game trả `{type:"store_reply", id, ok, message?, items?, owned?, counts?, waiting?, equipped?, money?, name?, lines?, orders?}` (chờ tối đa 20 giây).

## Ghép điện thoại

Chạy `npm start`. Vào `gaaglu.com/thiet-bi` trong Cú Đêm để lấy mã QR, hoặc lấy địa chỉ in ở terminal. Điện thoại phải cùng Wi-Fi với máy này, bấm bỏ qua cảnh báo chứng chỉ tự ký. Trang điện thoại hiện chỉ báo đã ghép; game nhận `phone_paired` trong `arg_bridge.gd`. Phần ống kính soi thế giới bên kia (WebXR, dấu ArUco) đã bỏ cùng hướng kinh dị. Cổng mặc định 8787, đổi bằng `NEH_PHONE_PORT`.

Nếu Electron báo `Cannot read properties of undefined (reading 'whenReady')`, chạy `unset ELECTRON_RUN_AS_NODE` rồi thử lại.
