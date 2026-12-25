# Bàn giao phiên làm việc

Cập nhật 2026-11-09. Đọc file này trước khi làm tiếp. Luật chơi ở [PROGRESSION.md](PROGRESSION.md), điện thoại ở [PHONE.md](PHONE.md), thế giới ở [ARG_WORLD.md](ARG_WORLD.md), asset ở [ASSETS.md](../ASSETS.md).

## Dự án và người dùng

- NEH School là game Godot 4.7 cho khóa luận tốt nghiệp. Mô tả đăng ký: "Trò chơi giải đố, điều tra góc nhìn thứ nhất theo hướng thực tế thay thế (ARG)".
- **Hướng hiện tại: chỉ điều tra và trinh thám.** Giáo viên hướng dẫn đã bác hướng kinh dị. Không ma quỷ, không linh hồn, không máu me, không người chết. Nhóm bạn phơi bày những chuyện trường đã đóng cửa che giấu: đêm lẻn vào trường lấy bằng chứng, ngày tra cứu trên web.
- **Cốt truyện đang được người dùng viết lại.** Chat và bài đăng cũ đã xóa; đừng tự viết cốt truyện mới khi chưa được yêu cầu.
- Người dùng xưng "anh", gọi trợ lý là "em". Trả lời tiếng Việt, ngắn, nói thẳng kết quả. Thích thấy chạy thật, phản hồi bằng ảnh chụp. Với UI phải tự chụp ảnh và xem trước khi báo xong.
- Thích asset có giấy phép bên ngoài (CC0) hơn âm thanh tự tổng hợp.

## Dọn ngày 2026-11-09

Đã gỡ khỏi code, dữ liệu, web và tài liệu:

- Thế giới linh hồn (phím B), ma học sinh, ba loại thực thể, hù ngẫu nhiên, combat QTE đánh ma, súng muối, chuông truy đuổi kiểu ma.
- An (hồn ma trên sân thượng), Lan, hội thoại visual novel với họ, AI chấm lời an ủi (`tools/soul_ai_*`).
- Quỷ Ghen Tị: AI vẫn dùng cho bác bảo vệ Đêm 1 nhưng đổi tên thành `hunt_director.gd` (A) và `guard_hunter.gd` (B); model quỷ đã xóa; menu nền giờ là bác bảo vệ cầm đèn pin.
- Ống kính điện thoại soi "thế giới bên kia" (render phụ, dấu ArUco, WebXR). **Kênh ghép điện thoại qua LAN và QR vẫn giữ** (`hub/web/phone.js`), trang điện thoại chỉ báo đã ghép, chờ dùng làm tay cầm (gyro, rung).
- Chat cũ (nhóm, Bà Sáu, Bảy Rô, Mười Gió), bài đăng Làng Ta/Fake và Sợi Chỉ, ba bài báo về NEH, ghi chú desktop nhắc "thế giới bên kia".
- Sổ ký ức An thay bằng **sổ điều tra** J (`case_journal.gd`, `data/evidence.json`).
- Giữ nguyên theo ý người dùng: gương vỡ trong nhà vệ sinh, côn trùng nhảy ra từ tủ, chìm trong bể nước rồi tỉnh dậy (đều không siêu nhiên).
- Điện thoại làm lại: nâng máy lên giữa màn hình, màn khóa tự mở, vuốt, cuộn quán tính ([PHONE.md](PHONE.md)).

Mọi thứ đã xóa vẫn còn trong lịch sử git (commit trước `7bcef53`).

## Mạch chơi

Năm chương, thứ tự trong `scripts/game_progress.gd`:

1. **Trở về:** khu phố, căn nhà mới, 19:40 đi ngủ.
2. **Giấc mơ:** một ngày đi học → 22:30 lẻn vào trường (cài tóc → gương vỡ → tủ côn trùng → gương cầm tay → trốn và bám theo bác bảo vệ → chụp giấy tờ ở B-302 → lẻn ra → phá cửa phòng kỹ thuật → đường hầm → bể nước) → mặt nước.
3. **Tỉnh giấc:** 05:52 ở nhà → khu phố.
4. **Hành động (Đêm chính):** đêm duy nhất ở trường thật, gộp từ Đêm 1 và Đêm 2 cũ → màn kết → menu.
5. **Sự thật:** đang khóa, để dành đồng cỏ cho đoạn kết.

Ngoài mạch chơi: buổi sáng đi bộ tới trường và buổi tối ở thị trấn (`school_morning.gd`, `school_evening.gd`, chỉ test mở), Đêm 1 cũ trốn tới 06:00 (chỉ còn ở Chơi mạng), đồng cỏ. Các mục bên dưới viết theo từng đợt làm nên còn tên cũ: "Đêm 0" là Giấc mơ, "Đêm 2" là Đêm chính, "Ngày 2" là ngày đi học trong Giấc mơ.

## Giấc mơ mặt nước (2026-11-14)

Sau bể nước ở hành lang đỏ, người chơi trồi lên ở `scenes/dream_shore.tscn` (chương "Đêm 0 · Mặt nước"), đi qua cổng trường thì mới tỉnh ở nhà. Sàn sụp thành vực rộng 99 m có ba đảo (`dream_rift.gd`); qua vực là năm câu đố, điều phối trong `dream_world.gd` (`STAGES`):

1. `bridge1`: lối đi vỡ chỉ liền khi đứng cạnh bàn học lẻ (`anamorphic_bridge.gd`, phấn chiếu bằng `anamorphic_path.gdshader`); chụp ảnh ở đó thì cầu thành thật.
2. `board`: tấm bảng chỉ có ở "ngày ấy". Ảnh mang vật đi: `memory_camera.gd` lưu transform của vật so với ống kính, đặt xuống là `mắt * rel`. Chụp ngang thì bảng nằm ngang, phải chụp dọc đầu bảng.
3. `leap`: hai bảng, khoảng trống 18 m, phải nhảy cóc. Chụp từ xa thì bảng rơi xa; không chụp được tấm đang đứng lên; hai bảng chung một ảnh thì dời cùng nhau.
4. `bridge2`: điểm nhìn (bàn lẻ lơ lửng) nằm ngoài vực, phải lấy tấm bảng của đảo làm cầu tàu ra đó.
5. `gate`: cổng xích; ảnh "ngày ấy" dán đúng góc thì cổng mở.
6. `lucid` (thêm 2026-11-14): qua cổng là "biết mình đang mơ" (`lucid_sky.gd`). Đồ trong sân (bàn giáo viên, sách khổng lồ, tờ giấy thi, bảng đen) nổi lên thành 16 bậc xoắn quanh cột cờ, lên tới biển mây; trên mây có cửa lớp sáng đèn, bước qua là tỉnh. Bốn bậc (`MISSING`) đã trôi đi: giữ chuột trái hoặc E để kéo vật về trước mắt, nhìn đâu vật tới đó, thả ra thì vật ở yên. Không kéo được vật đang đứng. Bậc thiếu cao gấp đôi tầm nhảy nên bắt buộc phải kéo. Không thua, không đếm giờ; rơi thì lơ lửng xuống nước rồi leo lại.

Nhảy (Space) có ở cả giấc mơ, nhẹ như không trọng lực (`dream_player.gd`). Trước cổng, khi bay gần như không trôi ngang (`AIR_DRIFT`), nên không nhảy tắt qua vực được. Sau cổng nhảy cao hơn, giữ Space khi rơi thì lơ lửng. Gờ thấp dưới 0.4 m được tự bước lên (`_step_up`): trước đây bảng đặt lệch vài cm so với mép đảo làm kẹt người chơi.

Người dùng muốn giấc mơ chill và ảo kiểu lucid dream, không căng thẳng. Đã bỏ tiếng nước đổ rì rào lúc sàn sập, giảm tiếng đổ vỡ và rung.

R xếp lại bảng của đảo hiện tại. Rơi xuống vực thì về đầu câu đố đang chơi. Kiểm tra: `tools/validate_dream.gd` (headless; giải hết năm câu, thử cả cách sai, rồi kéo bốn bậc thiếu và cho bot nhảy thật hết 16 bậc lên mây, vào cửa); ảnh: `tools/capture_dream.gd` ra `docs/dream-*.png` (cảnh lucid là `dream-6-*`).

## Giấc mơ đồng cỏ (2026-11-14)

(Hiện đã rút khỏi mạch chơi, để dành cho chương "Sự thật".) Trước đây thắng Đêm 1 cũ, bấm Enter ("Về nhà ngủ") là vào `scenes/dream_meadow.tscn`. Kết màn: qua cửa nhà trên hành tinh về lại đồng cỏ tối, nằm lên giường lần hai thì sang `town.tscn`.

- Mở đầu trong tối: đồng cỏ đồi lượn dưới trời u ám, chỉ có một chỗ sáng ở xa 90 m, nơi các tia sáng ánh cầu vồng rọi xuống một cái cây và một cái giường. Hàng cột điện đi xa dần vào sương.
- Tia sáng (`meadow_beam.gdshader`): 12 dải quad luôn xoay mặt về phía mắt, sáng theo hình chuông ngang dải, đáy mềm theo depth buffer nên hòa vào cỏ, không còn cạnh hay góc. Quầng sáng trên cỏ là một Decal tròn mờ dần, chỉ chiếu lớp 1; cây và giường đặt ở lớp 2 để không bị hắt xám.
- Bước vào vùng sáng thì trong 7 giây trời chuyển sang xanh mây trắng, bong bóng bay lên, cá bơi lượn trên không quanh cây; xa hơn có cá đuối và cá voi.
- E cạnh giường để nằm xuống, nhìn lên tán cây. Mắt chớp rồi nhắm hẳn. Trong lúc nhắm, trời chuyển sang đêm đầy sao và nhạc khu vui chơi nổi lên; mắt chớp mở ra vì tiếng nhạc.
- Ban đêm (`scripts/meadow/land_fold.gd`): đồng cỏ hóa ra là đáy của một cái hộp cỏ. Nhìn dọc trục x, hộp là hình vuông cạnh 220 m, góc bo bán kính 36 m, dài 2,4 km mỗi bên. Theo thứ tự: đáy là đồng cỏ có giường; tường là khu vui chơi (vòng đu quay, vòng ngựa gỗ, lều xiếc, quầy, xe bỏng ngô, trò đập búa, khinh khí cầu); trần có lối đất đèn lồng dẫn tới một ngôi nhà gạch đỏ bình thường; tường bên kia đi xuống lại đáy, thành một vòng khép kín. Trọng lực luôn hướng về mặt gần nhất (`up_at`: từ người chơi về hình chữ nhật lõi), xoay dần từng bước, nên qua góc không thấy dốc; validator đo dốc lớn nhất dưới chân dưới 1°. Đứng ở đâu ngửa đầu lên cũng thấy mặt đối diện; trên trần nhìn lên là đồng cỏ có giường. Sương đêm xanh nhạt (mật độ 0.0036) làm các mặt xa tan vào sương cho cảm giác vô tận; người dùng chê bản hộp 96 m là chật. Trăng không đổ bóng, vì có bóng thì các mặt che tối lẫn nhau.
- Shift để chạy trong mơ (7,5 m/s). Chạy từ giường tới cửa nhà mất khoảng 42 giây. Ra xa quá 170 m theo trục x thì bị đẩy nhẹ lại.
- Cỏ và đất trên các mặt hộp dùng chung shader với đồng cỏ (chế độ box, toạ độ u dọc x, s vòng quanh hộp). Kích thước hộp nằm ở `land_fold.gd` và được đưa vào shader bằng `box_uniforms`; `ground_height` làm phẳng hai mép đáy và bỏ đồi trong lòng hộp (sửa ở shader thì sửa cả `dream_meadow.gd`).
- Ngôi nhà dựng bằng code (`build_house` trong `land_fold.gd`, dùng lại cho nhà trên hành tinh). Cửa là lỗ thật xuyên tường. Bấm E thì cửa xoay vào trong, khung cửa đã hiện sẵn bên trong nhà, cứ thế đi xuyên qua (`portal.gd`).
- Bên trong nhà (`scripts/meadow/house_inside.gd`, đặt ở y = -6000):
  - Phòng khách to gấp 16 lần: trần 42 m, giấy dán tường vàng, sàn gỗ, thảm, sofa, ghế bành, đồng hồ quả lắc, kệ sách, cửa sổ trời đêm, rèm, và cánh cửa bé tí dưới chân tường (cửa ra).
  - Cầu thang xoắn bằng 24 chồng sách dẫn lên bàn trà. Trên bàn có đèn dầu và quả cầu thủy tinh; trong quả cầu là hành tinh tí hon có một mặt trời tí hon.
  - Bấm E vào quả cầu thì mắt rơi vào trong, độ cao giảm theo hàm mũ (kiểu "powers of ten"), rồi đứng trên hành tinh thật bán kính 45 m (`PLANET_AT`, ở z = -12000).
  - Quanh hành tinh có bản sao cả căn phòng phóng to K = 45 lần, ánh sáng phóng theo, nên khung hình cuối cú rơi khớp đúng khung hình đứng trên hành tinh, không bị cắt cảnh.
  - Trên hành tinh có nhà gạch, cây và giường. Giường chỉ để trang trí, không ngủ được (người dùng yêu cầu).
  - Cửa nhà gạch mở ra cảnh đầu tiên của màn: đồng cỏ tối, một chỗ sáng ở xa.
    - Lúc chạm quả cầu, game dựng thêm một bản `dream_meadow` ở chế độ `preview` (không có người chơi, HUD, hộp hay phần trong nhà) trong World3D riêng nằm bên trong SubViewport của cổng (`portal.gd`, `hand_over`).
    - Bước qua cửa thì chính bản đó được gắn lên làm cảnh hiện tại (`_into_first_meadow` rồi `begin_again`), không nạp lại nên không khựng. Người chơi đứng ở điểm xuất phát, quay về phía chỗ sáng.
    - Lần này (`again`) giường không dẫn sang ban đêm: nhắm mắt là tỉnh dậy thật, sang `town.tscn`.
- Cổng (`portal.gd`):
  - Camera phụ render vào SubViewport (HDR, chưa tonemap, để môi trường của mắt chỉnh màu một lần), hiện theo screen-space lên một hộp lộn trong ra sau khung cửa.
  - Chỉ render khi cửa trong tầm nhìn và gần (dưới 160 m).
  - Lớp hiển thị: vỏ nhà = 4 và màn cổng = 8, cả hai bị ẩn khỏi camera cổng. Phòng = 16, hành tinh = 32, bản sao phòng = 64; mỗi nhóm có đèn riêng, trăng chỉ chiếu 1|2|4.
  - Đi qua là `carry()`: dời vị trí, xoay `frame`, xoay vận tốc.
- Chỗ cho minigame giải đố sau này: căn phòng, kệ sách, đồng hồ, hành tinh.
- Khu vui chơi (bản to):
  - Quảng trường bán kính 34 m (`PLAZA`), tâm cách chân tường 42 m (`FAIR_AT`).
  - Đu quay cao 40 m, vòng ngựa gỗ, lều xiếc, đu dây xoay (`_swing_ride`), 8 quầy, 2 xe bỏng ngô, trò đập búa, 18 cột đèn lồng có dây bóng đèn và dây cờ đuôi nheo, 5 khinh khí cầu, pháo hoa nổ ngẫu nhiên kèm ánh chớp (`_tick_fireworks`).
  - Lối đi xuyên quảng trường (x từ -2 đến 5 theo trục z cục bộ) được giữ trống, không có vật cản.
- Đu quay (`scripts/meadow/ferris_wheel.gd`, thay cho GLB tĩnh):
  - Dựng bằng code: 12 cabin luôn treo thẳng, bình thường quay chậm.
  - Đứng ở bục rồi bấm E thì đu quay quay tới khi một cabin dừng đúng bục, người chơi ngồi vào. Vẫn nhìn quanh được; người ngồi tự nghiêng ra mép cabin theo hướng đang nhìn.
  - Lên 15 giây, lượn qua đỉnh 25 giây, xuống 15 giây, cả vòng khoảng 57 giây.
  - Gần đỉnh thì hiện một vòm sao bán kính 140 m quanh trục, chỉ nửa trên đường chân trời của tường, có Ngân Hà và mặt trăng. Pháo hoa nổ dày quanh đỉnh (`_tick_fireworks`).
  - Máy đấm lực dời ra (-12, 0, 3).
  - Ô vuông tối thấy xa xa từ khu vui chơi là ngôi nhà trên trần nhìn qua sương, không phải lỗi.
- Bóng đen (`scripts/meadow/fair_crowd.gd`):
  - 25 người đứng theo 11 nhóm, cộng 4 người đi dạo dọc lối đi. Thân là người Rocketbox tô đen, không có collider.
  - Mỗi nhóm nói lần lượt vài câu, mỗi câu trong một hộp thoại trên đầu người nói. Nói hết thì nghỉ 7–15 giây rồi lặp lại.
  - Hộp thoại chỉ hiện khi người chơi đứng cách người nói dưới 7 m (`HEAR`). Chữ và hộp dùng alpha cut nên không bị DOF làm nhòe. Kích thước hộp lấy theo chữ đã dàn trang.
  - Lời thoại nằm trong `GROUPS`.
- Di chuyển trong đồng cỏ bớt trơn: `floor_grip` 16 và `air_grip` 5 (mặc định của `dream_player.gd` vẫn là 5 và 3 cho giấc mơ mặt nước). Trong căn phòng khổng lồ dùng tiếng bước trên gỗ của Kenney.
- Tàu lượn siêu tốc (`scripts/meadow/roller_coaster.gd`, bản thường, dựng để chuẩn bị):
  - Đường ray là một `Curve3D` khép kín dài khoảng 750 m, nằm phía đông quảng trường (x từ 42 đến 300, z từ -30 đến 25, hệ toạ độ của khu vui chơi). Ray, xương sống, thanh ngang, cột đỡ và đèn LED dọc ray đều đùn ra theo khung của đường cong (`frame_at`).
  - Lộ trình: ga, đoạn phóng (đẩy 14 m/s² lên 40 m/s), dốc top hat cao 64 m, vòng lộn ngược bán kính 14 m, vòng xoắn nghiêng nửa vòng, ba gò nảy, khúc cua dài về ga.
  - Tàu 4 toa và sàn ga là của Kenney. Bấm E ở bục cạnh toa đầu là ngồi ghế đầu (`SEAT`); chạy theo trọng lực và lực cản, góc nhìn mở rộng theo tốc độ, phanh vào ga. Cả vòng khoảng 69 giây.
  - Chuyến bay giấc mơ (`scripts/meadow/coaster_dream.gd`):
    - Nhìn từ khu vui chơi, đây chỉ là một tàu lượn bình thường: sau vòng lộn, đường ray chạy dọc tường thêm gần 2 km, nhấp nhô, mất hút vào sương. Không có vòng sáng hay dấu hiệu gì (người dùng muốn đánh lừa người chơi).
    - Lối vào: trên đoạn chạy ra xa, tàu được tăng tốc lên 52 m/s và lao vào một khối mây. Mây đặc dần trong 300 m. Ở đỉnh một gò bằng phẳng (`SWAP_X` = 922), lúc mây đặc nhất, tàu được chuyển sang đường ray giấc mơ: không chớp trắng, không âm thanh "dịch chuyển". Đường ray giấc mơ nằm ở `DREAM_AT` (y = 15000), lớp hiển thị 128, môi trường riêng.
    - Hai bên chỗ chuyển nhìn giống hệt nhau: cùng sương xanh đêm, cùng ánh trăng chiếu lên tàu. Mây trôi vụt qua (`mist`) và tiếng gió đi theo toa đầu nên liền mạch.
    - Đường ray giấc mơ được dựng sẵn từng khúc mỗi khung hình (`prepare_step`) trong lúc tàu còn đang lao ra, nên không bị khựng.
    - Đường ray: là spline Catmull-Rom sinh dần 1000 m phía trước tàu và xóa 220 m phía sau, mỗi khúc dài 120 m. Tàu chạy 40–88 m/s tùy dốc.
    - Bốn vùng nối mượt vào nhau, xen giữa là đoạn chuyển 260 m:
      - biển đêm (sóng phát sáng, cột đá, phao đèn), tới 1100 m;
      - dưới đáy biển (sứa, tảo, cá voi, cá đuối, cá barramundi lấy từ đồng cỏ), tới 2200 m;
      - mây hoàng hôn (biển mây bên dưới, đèn trời bay lên), tới 3300 m;
      - vũ trụ (thiên thạch, hành tinh có vành, tinh vân), tới 4500 m.
    - Lối ra: lỗ khóa ánh sáng ở 4180 m. Sau đó đường ray thẳng và bằng phẳng, tàu giảm dần xuống 30 m/s và chìm vào mây. Tàu ra khỏi mây trên đường về (`RETURN_X` = 699), qua các gò rồi vào ga.
    - Đường ray thật dựng bằng mảng đỉnh trực tiếp (144 ms lúc nạp cảnh, trước là 424 ms). Đoạn chạy ra xa luôn cao hơn cỏ 0,6–8,6 m, không lún xuống đất.
    - Đoạn mây: người dùng chê mây che tầm nhìn. Giờ 70% số mây nằm dưới ray 32–70 m làm biển mây, phần còn lại cách ray từ 45 m trở ra; sương mỏng (0.0009); mặt trời lệch sang bên; hành tinh chỉ hiện khi gần tới vũ trụ.
  - Minigame "bắt mảnh ký ức":
    - 12 mảnh pha lê đặt dọc đường (`SHARDS`): bên cạnh, trên đầu, dưới ray.
    - Nhìn thẳng vào một mảnh khoảng 0,18 giây (hoặc bay xuyên qua nó) là nhặt được: mảnh lóe trắng, bay về phía mắt, có tiếng chuông.
    - Góc trên bên phải hiện "✦ Mảnh ký ức n/12"; giữa màn hình có tâm ngắm nhỏ.
    - Các mảnh đã nhặt được lưu vào `user://progress.cfg`, mục `meadow/memory_shards`, để sau này dùng cho việc thoát khỏi vòng lặp.
  - Âm thanh và hiệu ứng khi đi tàu:
    - Âm thanh: gió và tiếng rung to dần theo tốc độ, tiếng phóng, tiếng cổng sáng, tiếng vụt khi lướt qua vật thể, tiếng rơi xuống và trồi lên mặt nước, nhạc nền riêng khi đi tàu.
    - Hình: góc nhìn rộng ra theo tốc độ, camera rung, vệt tốc độ ở rìa màn hình, tia lửa ở bánh xe, bọt nước, chớp trắng; hiệu ứng mờ dịu bớt trong lúc bay.
  - Nhạc khu vui chơi giờ nhỏ dần khi đi xa (`unit_size` 12, `max_distance` 150) và tắt hẳn khi đi tàu.
  - Validator: bot tự quay đầu nhìn các mảnh và nhặt đủ 12/12; cả vòng đi tàu khoảng 134 giây.
- Mẫu đu quay miễn phí xoay được: đã tìm (Poly Pizza, OpenGameArt, các chợ asset) nhưng không có bản CC0 nào tách được vòng quay và cabin; bản đẹp đều trả phí. Vì vậy vẫn dùng đu quay dựng bằng code, cabin treo ra ngoài vành để không che tầm nhìn.
- Trò chơi ở khu vui chơi làm sau: chỗ đã chừa là các Marker3D `GameStall1..3`, `GameStriker`, `GameCarousel` trong node `Fair`. Lều xiếc giờ chỉ để trang trí.
- Không thua, không đếm giờ. Nhảy lơ lửng như giấc mơ mặt nước (dùng chung `dream_player.gd`, `lucid = true`). Đi xa hơn 150 m thì bị giữ lại nhẹ nhàng ở mép.
- Người dùng muốn cảm giác liminal space / dreamcore. Hậu kỳ `dreamcore_post.gdshader` gồm: nhòe rìa, quầng sáng, lệch màu, nâng vùng tối thành tím nhạt, hạt phim, viền tối. Thêm DOF làm mờ cảnh xa.
- Cỏ: ba lớp MultiMesh (8 / 16 / 32 m) chỉ mang số lượng; vị trí từng ngọn do shader tính, cùng hàm `ground_height()` với collider (sửa một bên thì phải sửa bên kia). Validator so collider với mặt đất vẽ ra.
- Đang dev nên chương này có `"open": true` trong `game_progress.gd`: luôn mở trong menu Chọn chương, không cần thắng Đêm 1.
- Tối ưu (đo bằng `tools/bench_meadow.gd`, `MEADOW_QUALITY=0|1|2`): mức đồ họa trong Cài đặt quyết định lượng cỏ, tầm cỏ dày, SSAO, DOF, tầm bóng; mức Nhẹ còn vẽ 3D ở 75% rồi FSR phóng lên và tắt bóng của cây. Bồ công anh và bụi cây đã giảm lưới. Trời chỉ tính lại bản đồ phản chiếu khi độ sáng đổi. Trên RTX 3060 ở chỗ nặng nhất (cạnh cây, ban ngày): Nhẹ 367 FPS, Cân bằng 233, Cao 177 (trước khi tối ưu: 160).
- Kiểm tra: `tools/validate_meadow.gd` (gồm cả đi thật qua chỗ gập tới lều). Ảnh: `tools/capture_meadow.gd` ra `docs/meadow-*.png`, cảnh đêm là `meadow-night-*`. Trên RTX 3060, mức Cân bằng ban đêm được 171–206 FPS.

## Menu chính Dream School (2026-12-05)

Màn hình đầu đổi tên thành **Dream School** (chơi chữ). Bỏ hẳn phòng học tối, bác bảo vệ và chữ đỏ rung, vì người dùng đã dặn không ma quỷ, máu me hay kinh dị. `scripts/menu_scene.gd` đã xóa.

- Nền (`scripts/menu/dream_backdrop.gd`): dựng `dream_meadow.tscn` ở chế độ `preview`, tắt `_process` của nó. Backdrop tự điều khiển trời, đèn và cá (`_paint`, gọi `_tick_fish`). Có camera, hậu kỳ dreamcore và nhạc `dream_ambient` riêng.
  - Mở màn ở "chỗ sáng" tối, sau 1,4 giây trời trong dần ra.
  - Bốn góc máy (`SHOTS`: Cây và giường, Bầy cá, Cánh đồng, Trên cao): lượn chậm quanh cây, tự chuyển sau 26 giây, lướt sang góc mới trong 3,5 giây, nghiêng nhẹ theo chuột. `FRAME_YAW` đẩy vật chính sang phải để chừa chỗ cho nút.
  - Bốn bầu trời (`SKIES`): Trời trong, Chỗ sáng, Hoàng hôn (có đèn trời bay lên), Đêm sao (có đom đóm). Chuyển trời bằng cách trộn dần, không cắt cảnh. Hoàng hôn dùng uniform mới `dusk` trong `meadow_sky.gdshader`, mặc định 0 nên giấc mơ thật không đổi.
  - Bong bóng bấm được (`menu_bubble.gdshader`, instance uniform): tối đa 12 quả, thỉnh thoảng có quả vàng. Bấm thì vỡ ra tia sáng và kêu chuông. Bấm vào cá thì cá lộn một vòng rồi bơi vụt đi. Rê chuột lên vật bấm được thì con trỏ thành bàn tay. Chọn vật theo toạ độ màn hình, không dùng physics.
- Tiêu đề (`scripts/menu/fractured_title.gd` + `fractured_title.gdshader`): chữ Quicksand vẽ vào SubViewport rồi cắt thành mảnh pha lê đổi màu pastel. Mở menu thì các mảnh ghép lại từ trái sang. Rê chuột thì mảnh hé ra, vết nứt sáng lên. Bấm thì vỡ tung rồi tự liền lại.
- Giao diện (`scripts/main_menu.gd`):
  - Nút kính mờ dùng theme dựng bằng code (`dream_theme`). Rê chuột lên nút thì nút nghiêng ra và kêu một nốt ngũ cung; các nút hiện lần lượt.
  - Góc phải dưới có bốn ô chọn trời và mũi tên đổi góc máy. Trời đã chọn lưu ở `user://menu.cfg` (`save_path`).
  - Esc quay về trang chính. Cài đặt dùng chung `settings_panel.gd`, menu chỉ phủ lại giao diện kính.
- Nút **Cửa hàng** mới chỉ là chỗ chờ: `open_shop()` hiện dòng "Cửa hàng sắp mở". Người dùng sẽ tự làm kiến trúc backend bằng stack khác; đừng tự dựng backend hay tiền tệ.
- Tên cửa sổ đặt lúc chạy (`DisplayServer.window_set_title("Dream School")`). `config/name` trong `project.godot` giữ nguyên, vì thư mục save `user://` đi theo tên đó.
- Kiểm tra: `tools/validate_menu.gd` (24 kiểm tra). Ảnh: `tools/capture_menu.gd` ra `docs/menu-*.png` (`MENU_VIEW=a,b` để chụp vài cảnh). Lệnh chụp mở cửa sổ thật, đụng chuột vào là lệch ảnh.

## Ngày 2 · Ở trường (2026-12-19)

Giờ là phần đầu của chương Giấc mơ, tan học là sang 22:30 lẻn vào trường; bước 7 trở đi (buổi tối ở thị trấn) đã rút khỏi mạch chơi (`day2` trong `game_progress.gd`, meta `school_day`). Lời thoại, manh mối, tin đồn và truyện tranh đều là **chữ giữ chỗ** trong `data/school_day.json`; người dùng sẽ tự viết. Câu hỏi các môn ở `data/class_questions.json`: 7 môn (Lý, Hóa, Sinh, Toán, Giải thuật, Lập trình, Lịch sử). Mỗi môn có `big` là 3 câu lý thuyết ngắn (kiểu «Vua Hàm Nghi lên ngôi năm nào», «x + 1 = 2 thì x = ?») kèm `notes` (giải thích từng đáp án) và `explain` (lời giải đầy đủ); `questions` là 8 câu nhỏ cũ, chỉ dùng khi môn chưa có câu lớn. Đáp án đúng luôn đứng đầu, game tự xáo.

Mạch chơi theo bản flow người dùng gửi (PART 2–12), người chơi tự đi hết. Tên nhân vật giữ nguyên. Mọi lời thoại lấy qua `day_state.line(story, key, about)`; khóa chưa viết thì hiện `[lời thoại giữ chỗ · about]`. Theo yêu cầu (2026-12-19), mọi lời thoại, manh mối, tin nghe lỏm, trang truyện và việc phụ đã có **bản viết tạm** bám theo mô tả của từng khóa (`"lines"` và các mục trong `data/school_day.json`), không còn chữ giữ chỗ trong game. Người dùng sửa thẳng trong file, không cần sửa code. Chân dung trong hộp thoại đổi theo người nói (`town_choices.talk`, dòng `[tên, lời, look]`; `day_state.LOOKS`). Danh sách 85 khóa cần viết nằm ở `"_lines_keys"` trong `data/school_day.json`, lời viết xong bỏ vào `"lines"`.

1. **06:30 ở nhà** (`school_morning.gd`): không có bảng lựa chọn, người chơi đi được ngay. Điện thoại (Tab) có:
   - tin nhắn nhóm trong Tili, mở chat thì bật cờ `day2_phone_checked`;
   - lịch học trong app **Lịch** (`phone_schedule.gd`, dạng thời khóa biểu theo giờ), mở thì bật `day2_schedule_checked` và ghi vào sổ.
   Học sinh đi trên đường Đồng Muối, ghế đá có bạn ngồi. **Cổng trường mở** (cánh cổng quay vào trong, `town_builder._school()` khi có meta `school_day`). Vào cổng thì sang `school_runtime.tscn`, giữ giờ thị trấn.
2. **Thời khóa biểu** (`school_day.gd`, `PERIODS`): Tiết 1 07:30–09:00 → giải lao 09:00–09:15 → Tiết 2 09:15–11:00 → hoạt động 11:00 (cô lab) → nghỉ trưa 12:00–13:00 → Tiết 3 13:00–14:30 → nghỉ ngắn → Tiết 4 14:45–16:15 → bàn nhóm → 16:30–17:30 CLB, xe buýt. Mỗi tiết một môn ngẫu nhiên. **Câu hỏi gộp thành 1 câu lớn duy nhất** (2026-12-25): chỉ Tiết 1 và Tiết 3 (`ASK_PERIODS`) giáo viên gọi «Xin mời em trả lời» (khóa `called_on`), người chơi chọn «Dạ, em xin trả lời», «Xin gợi ý» (gạch 2 đáp án sai) hoặc «Em không biết»; rồi giáo viên đọc 1 câu lý thuyết, 4 đáp án trên thẻ bên phải. Đúng hay sai giáo viên cũng giải thích, hộp thoại riêng chia trang (đáp án vừa chọn, rồi đáp án đúng và lý do), không hẹn giờ. Kiến thức: đúng +3, dùng gợi ý mà đúng +1. Tiết 2 chỉ nghe giảng (khóa `lecture`), Tiết 4 làm nhóm không hỏi (tham gia +1). Bài tập (thư viện, bạn cùng lớp) cũng chỉ 1 câu lớn có giải thích, đúng là xong. Không câu lớn nào lặp lại trong ngày (`pick_big`). Sau tiết không còn bảng hỏi thêm của giáo viên (bỏ 2026-12-25). Sau Tiết 1, bạn cùng bàn chỉ **thì thầm** 2 câu bằng phụ đề «Bơ Tồ (thì thầm): …», không có bảng chọn (`_seatmate_whisper`), kèm tiếng thì thầm CC0 phát từng âm tiết trong lúc chữ hiện (`assets/audio/whisper/`, `_whisper_while`): câu mở đầu, rồi chuyện bạn mất tích nếu đã đọc tin nhắn nhóm sáng nay (bật `asked_seatmate_about_missing`), không thì chuyện bài học. Rồi sang giải lao.
3. **Giờ nghỉ không có bảng lựa chọn** (yêu cầu 2026-12-19): giải lao 09:00, nghỉ trưa, nghỉ giữa giờ chiều và sau giờ học đều để người chơi tự đi. Nói chuyện với bạn, máy bán nước (mỗi lần bấm 1 lon, 1$), bảng tin chỉ hiện phụ đề và ghi sổ, không có menu. Nhóm bạn liên lạc bằng **tin nhắn** trong điện thoại ở trường (`day_phone.gd`: Tab mở, Esc đóng; có Tili, app Lịch, đồng hồ theo giờ trong game).
4. **Nghỉ trưa**: Bơ Tồ nhắn "Trưa đi ăn không? Tiện đi điều tra phòng câu lạc bộ luôn." và việc tìm 3 manh mối bắt đầu ngay. Các hoạt động (căn-tin, thư viện, lab, cờ, truyện, nhảy xa) vẫn mở bằng E ở đúng chỗ, giới hạn 1 việc chính + 1 việc ngắn (bị chặn thì chỉ hiện gợi ý). Nghỉ giữa giờ chiều: thông báo của trường gửi vào chat "Trường NEH".
5. **16:15 tan học**: tự do. Ba Rô nhắn "Ra chỗ cũ không?", trả lời ngay trong chat bằng nút **Ok / Không đi** (`phone.ask`, `hangout`).
   - *Ok*: chuyển cảnh thẳng lên **chỗ cũ: sân thượng khu A** (`OLD_SPOT`, cạnh bảng "KHU A / SÂN THƯỢNG", nơi ít người) và bắt đầu bàn. Sau đó chọn *tiếp tục*, *kiểm chứng* hay *nghỉ* (cờ `group_*`).
   - *Không đi*: không phải chọn gì thêm, đi tự do tới 17:30.
6. **Sau giờ học**: các CLB đông nhất. **Xe buýt đưa đón đỗ ngoài cổng** (`SCHOOL_BUS`). E ở cổng (`BUS_GATE`) để lên xe về Bến Trầu; 17:30 thì tự về.
7. **17:30 thị trấn** (`school_evening.gd`): làm thêm (giao hàng, cà phê, sửa đồ ở chợ, sắp sách ở sạp sách). **20:30 họp nhóm** trước quán nước (hoặc nhắn qua điện thoại tới 21:30): chia sẻ manh mối (tất cả / đã kiểm chứng / giữ lại / hỏi từng người), rồi chọn *tối nay* hay *để khi khác* (`night_plan`, cờ `night2_*`). *Tối nay*: 22:00 vào cổng là Đêm 2. *Để khi khác*: cổng khóa, về ngủ sang ngày sau.

Dữ liệu lưu thêm trong `night_gear` (`day_state.gd`): `knowledge`, `flags`, `relations`, `notes` (ghi chú, có cờ đã kiểm chứng), `today_subjects`.

**Việc phụ khi đi làm thêm** (`scripts/town/job_events.gd`, gọi từ `town_world.job_done`):
- Sau mỗi ca: 60% có một việc phụ (ca đầu luôn có). Việc phụ hiện là một dòng mục tiêu riêng, mỗi loại một lần mỗi ngày.
  - *cụ ông* trước bưu điện: dắt qua đường hoặc chỉ chỗ có vạch.
  - *du côn* ở Góc Cờ: lên tiếng (chắc thành công khi kiến thức ≥ 4) hoặc gọi bác dân phòng (10 phút).
  - *mất ví ở chợ*: xem hiện trường, hỏi 3 người. Đặc điểm sinh ngẫu nhiên, chỉ thủ phạm khớp đủ 3. Hai lần đoán, đúng thì +5$.
- Sau mỗi ca: 40% nghe được thông tin ẩn về vụ án (ca đầu luôn có), ghi vào ghi chú `job_info_1..4` ở dạng **chưa kiểm chứng**.
- Cụ ông dùng `Male_Adult_14:grey`: hậu tố `:grey` trong `town_person.gd` làm bạc tóc bằng shader, vì bộ Rocketbox không có người già.

**Tili kiểu app chat** (`phone_tili.gd`): nhóm (trạng thái có "thành viên" hoặc dấu phẩy) hiện avatar và tên màu ở tin đầu của mỗi lượt. Đầu chat có nhãn "Hôm nay". Nút trả lời nhanh chỉ hiện ở đúng cuộc trò chuyện vừa nhắn tới (`replies_for`).

**Xe buýt thị trấn** (`scripts/town/town_shuttle.gd`): chạy qua lại giữa Cổng Trường NEH và Bến Trầu · Hẻm 31, khoảng 233 m. Mỗi trạm có biển, E để đi, chuyến đi mất 7 phút. **Bản đồ điện thoại** có khu trường và nút "Trường THPT NEH" (`phone_maps.gd`).

Trường đông người (`school_life.gd`):
- giờ học khoảng 300 người;
- giải lao và trưa: thêm học sinh đi lại (`BREAK_WALKERS`), khoảng 156 người;
- chiều là giờ CLB đông nhất: CLB ngoài sân, phòng, nhảy xa, đi lại, khoảng 217 người, 26 người đang đi.

Chỉ người trong 42 m và cùng tầng mới hiện. Các phòng học có trang trí (`classroom_decor.gd`, 18 phòng): băng rôn trên bảng, đồng hồ, nội quy, bảng tin lớp, 4 quạt trần.

Giao diện ban ngày dùng chung kiểu UI của cả game (bản ở PR gần nhất): khung tối viền xanh ngọc như hộp thoại, chữ Grenze màu kem, phím màu vàng. Người dùng đã yêu cầu (2026-12-19) không dùng kiểu "trường học" (giấy vở, Quicksand, navy) mà theo UI cũ. `scripts/day/school_ui.gd` giữ tên hằng cũ (PAPER = nền khung, INK = chữ, BLUE = màu nhấn) nhưng mang màu và font của UI cũ; biển trong thế giới (`day_props.gd` plaque) vẫn dùng Quicksand qua `sign_font()`.

`day_hud.gd` (kế thừa `cement_hud.gd`, nên phần mục tiêu, mẹo, dấu chỉ đường giống Đêm 2):
- góc phải trên: giờ như HUD đêm, dòng "Ngày n · tiết hiện tại", thời khóa biểu trong khung tối kiểu bảng phím (T để thu gọn);
- dưới trái: ví, kiến thức, manh mối, thanh thể lực (tia sét + thanh xám như ban đêm);
- bảng phím bên phải (`key_hints.gd`) hiện phím ban ngày, ẩn khi đang mở quiz/card/phiếu/cờ.

Card (`day_card.gd`), câu hỏi trên lớp (`class_quiz.gd`) và phiếu thực hành (`circuit_puzzle.gd`) là khung tối như bảng lựa chọn của truyện; phiếu thực hành giữ lưới mờ và sơ đồ mạch. Màn chuyển tiết là chữ kem trên nền đen như banner thị trấn.

Phòng và chuyển cảnh ban ngày:
- **Phòng bảo vệ A-106 giống hệt Đêm 2.** `camera_system.gd` có `setup_day()`: dựng phòng, 9 camera, màn hình chiếu hình thật, tủ máy chủ, bàn trà, tủ sắt, nhưng không chạy logic canh gác (`day_mode`). Bác bảo vệ ngồi trực, E để chào (lời thoại giữ chỗ). `school_life.gd` bỏ A-106 khỏi danh sách lớp.
- **Thư viện A-105** (`library_room.gd`):
  - kệ tường và 3 dãy kệ hai mặt có biển môn;
  - khu đọc có thảm, đèn bàn xanh, 12 ghế cho người đọc;
  - quầy mượn trả có thủ thư, sổ mượn (manh mối), hộp trả sách;
  - máy tra cứu, bàn "Sách mới về", góc ghế bành cạnh cửa sổ.
  Sách là MultiMesh hộp màu (`day_props.bookcase()`). Ban đêm thư viện vẫn giữ như map sinh ra.
- **Phòng CLB A-206** (`club_room.gd`) chia 3 khu, mỗi khu có băng rôn treo trần:
  - cờ vua: thảm ca-rô, 3 bàn, bàn cờ treo tường, bảng giải đấu;
  - truyện tranh: kệ truyện, sofa, ghế lười, bàn vẽ, trang vẽ ghim tường;
  - nhảy xa: thảm tập có vạch mét, rào, nón, tủ cúp, kệ giày, bảng đăng ký, bảng kỷ niệm.
- Ban ngày ẩn pin, thuốc, phấn và cổng thoát của các đêm (`_put_away_night_pickups`).
- **Màn loading** (`loading_screen.gd`): giống màn "Đang tải màn chơi" của `game_shell.gd` (nền đen, chữ kem, phần trăm); tải cảnh ở luồng nền, chờ cảnh mới dựng xong mới mờ đi. Dùng khi vào trường, tan học ra thị trấn, vào Đêm 2, sang ngày mới. Các test chờ đổi cảnh theo giây (tối đa 40 s).
- **Câu hỏi tự chuyển:** chọn xong thì sau 2–4,5 giây (tùy độ dài lời giải) tự sang câu tiếp, có thanh đếm ngược; Enter để qua ngay.

Tham khảo thiết kế: người dùng có gửi một bản GDD "Chapter 01 — Daytime" (lịch nhiều tiết, mỗi môn một minigame riêng, CLB, chỉ số, việc làm thêm) để phát triển tiếp. **Không lấy tên nhân vật** trong bản đó.

Tài sản: `assets/day/food_tray.glb`, `comic_stack.glb` dựng bằng `tools/blender/make_day_assets.py` (Blender chạy nền), ghi trong ASSETS.md.

Kiểm tra: `validate_school_morning.gd` (25), `validate_school_day.gd` (96, chạy hết ngày tới lúc ra thị trấn), `validate_school_evening.gd` (34), `validate_job_events.gd` (20: việc phụ, thông tin ẩn, xe buýt, bản đồ). Bốn test này tự cất và trả lại file save `user://night_gear.cfg`. Ảnh: `tools/capture_school_day.gd` ra `docs/school-day-*.png` (cần display).

## Cách chạy

```sh
cd hub && npm start        # trình duyệt Cú Đêm + web + cổng LAN 8787
npm run start:game         # như trên, tự mở game
node hub/test/webs.js      # web giả qua HTTP thật
node hub/test/desktop.js   # lối tắt desktop, chỉ trong HOME tạm
node hub/test/game_link.js # Godot thật với web stack thật
```

Điện thoại: trong Cú Đêm vào `gaaglu.com/thiet-bi`, quét QR, bỏ qua cảnh báo chứng chỉ tự ký. Cần cùng Wi-Fi. Chứng chỉ lưu ở `~/.config/neh-school/lens-cert.json` (giữ tên cũ để điện thoại không phải chấp nhận lại).

## Kiến trúc hub

```text
Electron hub (hub/main.js)
├─ Cú Đêm: trình duyệt giả, chặn request bằng protocol.handle
├─ web stack hub/web/server.js, 127.0.0.1 cổng ngẫu nhiên, /game là WebSocket cho Godot
├─ cổng LAN HTTPS hub/web/phone.js, trang hub/web/phone-page.*
└─ ~/.config/neh-school/hub.json: port + token để Godot tìm hub
```

| Phần | File |
| --- | --- |
| Trình duyệt, tab, ghé trang thật, Peter cáu | `hub/main.js`, `hub/shell/`, `hub/profiles.js` |
| Tìm kiếm thật bằng cửa sổ ẩn | `hub/realweb.js` |
| Gaaglu, trộn kết quả, chặn từ khóa tự hại | `hub/web/sites.js` |
| Báo, trường, cổng dân cư, Làng Ta, Sợi Chỉ | `hub/web/news*.js`, `school.js`, `registry.js`, `social.js`, `soichi.js` |
| Phía game | `scripts/arg_bridge.gd` (`phone_paired` khi có điện thoại ghép) |

Tin nhắn hub → game: `door_bang`, `phone` (`on`), `phone_input`, `contact` (Sợi Chỉ, hiện chưa có liên hệ nào). Game → hub: `state`, `install_gaaglu`.

## Ranh giới phải giữ

- Không sao chép logo, tên, giao diện của Chrome, Google, báo hay hãng điện thoại thật, kể cả khi đổi màu.
- Người, trường, cơ quan, sự kiện trong game đều hư cấu.
- Từ khóa tự hại luôn thoát khỏi thế giới giả, hiện thông tin hỗ trợ thật (111, 115).
- Không sửa file hosts, không cài CA, không autostart, không đụng file thật của người chơi. Lối tắt desktop chỉ khi người chơi đồng ý ở màn hình đầu; gỡ bằng `npm run remove-desktop`.
- Chỉ dùng asset có giấy phép rõ, ghi vào `ASSETS.md`.
- Mọi cơ chế điện thoại thật phải có phương án chơi không cần điện thoại.

## Bẫy môi trường

- `ELECTRON_RUN_AS_NODE=1` được truyền từ VS Code: phải `unset` trước khi chạy Electron.
- **Người dùng thường đang chạy `npm start` và Godot.** Không kill rộng. Test song song: đặt `NEH_PHONE_PORT=8799`, `NEH_HUB_SESSION=<file tạm>`, `HOME=<thư mục tạm>` cho Electron.
- Wrapper `godot` tìm binary theo `HOME`, nên không đổi `HOME` khi gọi godot.
- Dự án co giãn canvas: test gửi chuột phải đổi sang tọa độ cửa sổ bằng `root.get_final_transform()` (xem `tools/validate_phone.gd`).
- Sau `change_scene_to_file` scene rời cây ngay; đổi scene từ trong xử lý input thì dùng `call_deferred`.
- Bản build phải dùng `tools/package_build.sh`: hub, `data/` và ảnh `docs/` nằm cạnh file chạy.

## Trạng thái kiểm thử (2026-11-09)

Qua: map, annex, progression (104), tunnel (56), chute, opening, night_one (60), hunter, hunter_smart, gear, chalk, menu, home, prologue, town, muoi_gio, caro, chess_rules, day_handover, quest, phone (19, cần display), và ba test hub.

Đỏ:
- `validate_runtime.gd`: đọc `MultiMesh.placements` không tồn tại; lỗi có từ trước đợt dọn.

## Việc còn lại

- Người dùng viết cốt truyện mới; sau đó thêm chat (`home_story.gd`), bài đăng (`data/social_posts.json`, `data/soichi_posts.json`), bài báo, bằng chứng (`data/evidence.json`).
- Thoại của Bảy Rô (`scripts/caro/caro_people.gd`, `REVEAL`) vẫn nói về An bị bắt nạt năm 2009; đã bỏ phần siêu nhiên, giữ chờ cốt truyện mới.
- Minigame cờ vua (ba đối thủ, Thầy Khải và đoạn thoại `LORE`) đã bị gỡ (2026-12-14). Bàn cờ ở Góc Cờ, quán trà và menu chỉ còn là trang trí, vẫn dùng `scripts/chess/chess_rules.gd` + `chess_table.gd`. Code cũ còn trong git history.
- Kênh điện thoại: dựng tay cầm gyro/rung cho minigame.
- `school_runtime.tscn` còn metadata `realm_placements` cũ của các batch nội thất; vô hại, sẽ mất khi sinh lại runtime bằng `tools/optimize_map.gd` sau khi sửa `tools/runtime_optimizer.gd`.
- Thêm preset Windows; web cần màn hình thông báo riêng tư và nút tắt web thật trước khi cho người ngoài chơi.
