# Tiến trình Giấc mơ và Đêm chính

Tên gọi: **Giấc mơ** là Đêm 0 cũ (`night0` trong code), **Đêm chính** là đêm gộp từ Đêm 1 và Đêm 2 cũ (`night1`, `cement_night`). Tên trong code giữ nguyên. Trên màn hình không đánh số đêm: cả hai mở bằng "22:30 · TRƯỜNG NEH".

Cập nhật 2026-12-15. Game không còn yếu tố siêu nhiên: không ma, không thế giới linh hồn, không An hay Lan, không máu. Đối thủ duy nhất là bác bảo vệ trường. Cốt truyện đang được viết lại; phần dưới là những gì đang chạy được trong code.

## Giấc mơ (`school_progression.gd`)

Peter ngủ trong căn nhà mới và mơ thấy mình cùng nhóm lẻn vào Trường NEH. Giấc mơ kết thúc bằng việc tỉnh dậy ở nhà.

| Chặng | Nội dung | Code |
| --- | --- | --- |
| Mở đầu 22:30 | Nhóm tới bằng van, cắt khóa cửa bảo trì, đi vào sân ([OPENING](OPENING.md)) | `opening_cinematic.gd` |
| Phòng 103 sáng đèn | Hai ô cửa kính sáng vàng, đèn tuýp chập chờn. Phòng trống, chỉ có chiếc cài tóc nhựa hồng gãy đôi. E nhặt: **bằng chứng 1** | `classroom_lure.gd`, `night_story_interactable.gd` |
| Tiếng vỡ trên lầu | 1,3 giây sau, gương nhà vệ sinh A-203 (ngay trên 103) rơi làm bể vòi. Nước tràn ra hành lang và thấm xuống trần 103 | `restroom_scene.gd` |
| Nhà vệ sinh A-203 | Gương vỡ, tủ đồ hé cửa có thứ chói sáng. E mở tủ: gián và nhện tràn ra (không gây sát thương). Lấy chiếc gương cầm tay vỡ: **bằng chứng 2** | `insect_swarm.gd`, `restroom_cabinet.gd` |
| Trốn | Bác bảo vệ nghe tiếng, lên soát tầng 2, đẩy từng cửa buồng. Trốn trong buồng, giữ Space nín thở. Tiếng đổ trên tầng 3 kéo bác đi | `guard_prologue.gd`, `security_guard.gd`, `restroom_stall.gd` |
| Bám theo | Bám bác lên B-302, đi nhẹ, tránh đèn pin và những lần bác ngoái lại. Cách quá 22 m trong 4 giây là mất dấu, chơi lại đoạn bám | `guard_prologue.gd` |
| Chụp giấy tờ | Máy ảnh chỉ dùng được ở B-302. Chụp tập giấy và tấm ảnh lớp học bác đang dọn: **bằng chứng 3**. Flash làm lộ người chơi | `camera_flash.gd`, `camera_viewfinder.gd` |
| Lẻn ra | 4 giây để chui vào tủ hành lang, bác đứng nghe trước tủ. Sau đó bác lục tầng 2 và 3 trên navmesh, người chơi phải lẻn ra cổng chính | `guard_prologue.gd`, `hiding_spot.gd` |
| Phá cửa | Cổng bị xích, bác quát từ cửa sổ tầng 3. 20 giây (+4 giây mỗi lần thua, tối đa 28): lấy tua vít, tháo 4 con vít (giữ chuột trái, xoay 3 vòng), spam Space đạp cửa phòng kỹ thuật | `school_escape.gd`, `door_breaker.gd` |
| Đường hầm | Mạng hầm kỹ thuật đèn đỏ khẩn cấp. Bác đuổi theo đường ngắn nhất, hai lần chui cửa phòng bơm ra chặn đầu. Có vết nứt phải nhảy, cầu thang gãy, cống trượt (nghiêng để né rebar và dây điện) | `tunnel_escape.gd`, `corridor_chute.gd`, `corridor_spiders.gd`, `tunnel_fx.gd` |
| Bể nước | Cảnh dựng: nhìn xuống, quay lại thấy bác, lấy đà, nhảy hụt, bám tấm ván rồi ván gãy. Rơi xuống bể, chìm dần, tỉnh dậy ở nhà | `tunnel_escape.gd` (`BEATS`), `finish_dream` |

Ánh sáng, tiếng động và vệt nước dẫn đường; HUD không kể lại sự kiện. Bằng chứng nằm trong sổ điều tra (J, `case_journal.gd`, dữ liệu `data/evidence.json`).

## Đêm chính · Căn phòng bị bịt

Từ 2026-12-15, Đêm 1 và Đêm 2 cũ gộp thành một đêm chơi một mình, là chương cuối hiện có. Vào từ cổng trường ở khu phố, chương Tỉnh giấc (`world._begin_cement_night`, meta `cement_night`, code trong `scripts/cement/`).

- **Mạch:** ảnh cũ ở phòng hiệu trưởng → chụp lại bằng điện thoại, tìm 4 chỗ khác → ô cửa bị trát xi măng → lấy rìu ở nhà kho → phá tường → mở két → màn kết → menu.
- **Túi 6 ô** (`_pack_bag`): đèn pin, một ô giữ cho rìu (`player.reserved_slot`), điện thoại (không vứt được), tối đa 3 món mua ở tiệm. Phấn và lon rỗng đều là mồi nhử.
- **Rút dây từng camera** (`camera_cables.gd`): cạnh mỗi camera có một hộp dây trên tường, nằm ngoài tầm nhìn của chính nó. Giữ E 3 giây thì camera đó mù, màn hình của nó báo "MẤT TÍN HIỆU". Bác trực camera đang ngồi ghế thì 6 giây sau nhận ra và gọi bác tuần tra tới cắm lại (10 giây); ghế trống thì không ai biết. Bị tiếng động kéo đi thì khoảng 12 giây sau bác được gọi lại. Mỗi hộp rút được 2 lần, sau đó bác khóa hộp.
- **Phá điện** (`camera_system.gd`): gạt cầu dao tổng ở nhà kho thiết bị làm cả trường tối, tắt camera và máy tính hiệu trưởng. Bác trực camera chạy tới sửa (15 giây, 45 giây nếu bị lấy cầu chì), bác tuần tra tới soát quanh nhà kho. Trường tối khoảng 1 phút, ghế trực camera trống khoảng 2 phút. Tối đa 2 lần mỗi đêm, cầu chì chỉ lấy được một lần.
- **Mồi nhử** (`distractions.gd`): hai kệ gỗ ở hành lang tầng 1 khu A và khu B (xô đổ, bác nào ở gần thì tới xem, mỗi kệ 1 lần).
- **Nín thở khi trốn** (`cement_night.gd`, `garden_shed.gd`): trốn trong tủ sắt hay gầm bàn, khi bảo vệ tới gần (≤ 6 m báo mẹo, ≤ 2,2 m là sát chỗ trốn) phải nín thở: im lặng với mic nếu mic bật (`GameShell.mic`), không có mic thì giữ Space (khoảng 4 giây, hết hơi sẽ ho). Buông quá 0,6 giây khi bảo vệ đứng sát là bị lôi ra. Gầm bàn nhà kho vườn cũng dùng cách này. Mọi chỗ trốn dùng chung một thanh nhỏ (`compact_hud.gd`): có mic ghi "IM LẶNG" và hiện độ ồn (xanh tới đỏ, đầy là bảo vệ nghe thấy), không mic ghi "GIỮ SPACE ĐỂ IM LẶNG" và hiện hơi còn lại. Mic vừa bật được bỏ qua tối đa 1,5 giây để đo tiếng ồn phòng; mic không có tiếng thì tự về Space. Chọn mic, độ nhạy và nói thử ở Cài đặt (`settings_panel.gd`).
- **Mã két** (`torn_note.gd`, từ chuỗi câu đố của phòng thử `scenes/test_room.tscn`): nhặt 3 nắm giấy bị xé (ngăn kéo hiệu trưởng B-104, bàn giáo viên A-201, bàn đọc thư viện B-101) → ghép ở bàn trong phòng lưu A-101 → chụp tờ giấy bằng điện thoại (chuột phải ngắm, lăn để phóng to) → lấy đĩa mềm ở thư viện A-105 → trên máy tính hiệu trưởng, quét ảnh rồi đặt cửa sổ tệp hỏng lên bản quét, 4 số lộ qua các lỗ là mã. Mã đổi mỗi đêm. Làm được từ đầu đêm, không cần chờ phá tường. Chữ trên tờ giấy là chữ giả, chờ nội dung.
- **Bị bắt:** quay lại lần lưu gần nhất, gồm cả tình trạng điện, mồi nhử đã dùng, túi đồ, máu, pin và đồ nhặt trong trường.
- **Xong đêm** (`_settle_gear`): nhận 150$, đồ mua chưa dùng được mang về, trừ phấn.
- **Giấc mơ đồng cỏ** (`scenes/dream_meadow.tscn`) đã rút khỏi danh sách chương, giữ lại để làm endgame.

## Đêm 1 cũ · Trốn bác bảo vệ tới 06:00 (chỉ còn ở Chơi mạng)

Bản chơi đơn chỉ còn tool và test mở được, luật vẫn dùng cho Chơi mạng (`world._begin_night_one`, meta `night_one`). Giữ lại vì AI săn sẽ dùng cho phase 2 của đêm gộp. Trường vẫn là trường bình thường (`world.guard_night`).

- **Đội:** người chơi và 3 bạn AI: Ba Rô, Huna, Bơ Tồ (`hunt_team.gd`, `teammate_bot.gd`). Code viết theo danh sách người chơi để sau này thay bot bằng người qua mạng.
- **Thanh 600 giây:** mỗi lần bị bắt trừ 200 giây, thanh tiếp tục chảy khi bị nhốt. Cả đội cùng bị giữ một lúc là thua; sống tới 06:00 là thắng.
- **Bị bắt:** bác lôi người đó tới phòng nhốt gần nhất (A-101, A-108, B-1101, B-1105) rồi khóa cửa. Lúc bị lôi, bấm A/D luân phiên để vùng ra; mỗi lần thoát, lần sau khó hơn 50%. Trong phòng nhốt đi lại được nhưng không ra được cửa; đồng đội giữ E 3 giây ở ngoài để mở.
- **Bác bảo vệ:** AI hai tầng. A (`hunt_director.gd`) biết vị trí mọi người nhưng chỉ được gợi ý một vùng. B (`guard_hunter.gd`) chỉ biết điều thấy và nghe, tự lục phòng và chỗ nấp, đứng nghe trước tủ (nín thở để thoát). Tốc độ gốc bằng 105% người chơi chạy và tăng dần khi rượt; leo cửa sổ, dọn kệ đổ hay đóng ván làm tốc độ về mức gốc. Bác nhớ các khe thấp đã thấy học sinh chui và quay lại đóng ván; giữ E 5 giây để gỡ, hoặc trượt vào phá ván và mất 25% sức khỏe. Bác không bao giờ bị gọi lui.
- **Tịch thu:** đồ bác giữ lại (`guard_hunter.confiscated`) xuất hiện ở tiệm không tên, chuộc lại nửa giá (`night_gear.gd`).
- **Sân trường để trống:** bãi kiting (8 ô vòng có chồng thùng, cửa sổ, khe kệ, khe thấp) đã bỏ ngày 2026-12-23, không còn chỗ chạy vòng câu giờ. Code cũ (`kiting_course.gd`, `kiting_pallet.gd`) còn trong repo nhưng không đêm nào dựng nữa. Navmesh `scenes/hunt_navigation.tres` đã bake lại theo sân trống.
- **Người chơi:** stamina 420 (chạy khoảng 22 giây), thanh mệt khi bị rượt lâu (không có ở Chơi mạng), Space leo cửa sổ/kệ đổ, E gạt kệ, giữ chuột phải quay đầu nhìn sau, Z/X nghiêng người.
- F9 hiện trạng thái A và B để chẩn đoán.

## Đồng hồ

Bắt đầu 22:30, chạy liên tục; mặc định 22:30–06:00 là 12 phút thực (`night_duration_seconds`). Biến cố phụ thuộc hành động, không phụ thuộc mốc giờ. Esc dừng đồng hồ; J và M không dừng.

## TEST

H + P: bất tử, tốc độ ×3, bỏ qua chuỗi Giấc mơ, đủ ba bằng chứng. Esc → **TEST · Hoàn thành đêm** nhảy tới 06:00. Lượt có dùng TEST được ghi trên màn kết.

## Kiểm tra

```sh
godot --headless --fixed-fps 60 --path . --script tools/validate_progression.gd   # Giấc mơ, 106 kiểm tra
godot --headless --fixed-fps 60 --path . --script tools/validate_tunnel.gd        # đường hầm, có bot chạy thật
godot --headless --fixed-fps 60 --path . --script tools/validate_chute.gd         # cống trượt
godot --headless --path . --fixed-fps 60 --script tools/validate_torn_note.gd      # Mã két, 38 kiểm tra
godot --headless --path . --fixed-fps 60 --script tools/validate_camera_cables.gd  # Rút dây từng camera, 47 kiểm tra
godot --headless --path . --fixed-fps 60 --script tools/validate_hiding_breath.gd  # Nín thở khi trốn, 18 kiểm tra
godot --headless --path . --script tools/validate_night_one.gd                    # Đêm 1 cũ và luật Chơi mạng
godot --headless --path . --script tools/validate_hunter.gd                       # AI A/B của bác bảo vệ
godot --headless --path . --script tools/validate_hunter_smart.gd
godot --headless --path . --script tools/validate_gear.gd
godot --headless --path . --script tools/measure_guard_chase.gd                   # đo cân bằng rượt đuổi
godot --path . --script tools/capture_guard.gd --resolution 1280x720
godot --path . --script tools/capture_night_one.gd --resolution 1280x720
```

Ảnh: `docs/guard-*.png`, `docs/prologue-*.png`, `docs/tunnel-*.png`, `docs/slide-*.png`, `docs/night1-*.png`.
