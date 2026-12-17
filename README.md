# theMythOf-rootPhone — Reno Z Toolkit

Một file `.bat` duy nhất, có menu tương tác, để **root Oppo Reno Z (CPH1979)** và **cho điện thoại đi qua Burp Suite** phục vụ pentest ứng dụng Android trên máy thật.

```
  ╔══════════════════════════════════════════════════════════════════╗
  ║                      RENO Z TOOLKIT  v1.0.0                      ║
  ║              root + Burp cho Oppo Reno Z (CPH1979)               ║
  ╚══════════════════════════════════════════════════════════════════╝

   ● Điện thoại  CPH1979 · mt6779 · Android 10
   ● Root        có (Magisk)
   ● CA Burp     đã nằm trong system store
   ● Proxy       đang bật → 127.0.0.1:8080 (qua cáp)
   ● Burp (PC)   đang nghe ở 127.0.0.1:8080

   HẰNG NGÀY
 ►  1  Bật proxy qua cáp USB (cắm cáp vào để test)
    2  Tắt proxy (trước khi rút cáp)
    3  Mở thử https://example.com trên điện thoại
   CÀI ĐẶT
    4  Cài CA của Burp máy này (lần đầu / đổi máy Burp)
    5  Đổi cổng Burp
   ROOT
    6  Trình hướng dẫn root (9 bước, tự chạy tiếp chỗ dở)
    7  Cứu máy: ghi lại boot gốc
   KHÁC
    8  Mở thư mục làm việc (backup, logs, tools)
    R  Làm mới trạng thái
    Q  Thoát
```

> [!WARNING]
> - Chỉ dùng trên **điện thoại của chính bạn**. Root và mở khoá bootloader làm mất bảo hành, có thể làm app ngân hàng ngừng chạy.
> - Bước mở khoá **xoá sạch dữ liệu** trên điện thoại (script bắt gõ `XOA` mới làm).
> - Ghi nhầm phân vùng có thể làm máy không khởi động. Toolkit luôn **sao lưu trước** và có mục **Cứu máy**, nhưng bạn tự chịu rủi ro.
> - Toolkit **chỉ chạy trên Oppo Reno Z CPH1979 (chip MT6779)**: nó kiểm tra model/chip và dừng lại với máy khác.

## Yêu cầu

| | |
|---|---|
| Máy tính | Windows 10/11 64-bit, có Internet (lần đầu tải công cụ) |
| Điện thoại | Oppo Reno Z **CPH1979**, pin > 50% |
| Cáp | Cáp truyền dữ liệu (tốt nhất cáp zin), cắm thẳng vào máy, không qua hub |
| Burp | Burp Suite (Community/Pro), listener `127.0.0.1:8080` |

Quy trình đã được chạy thực tế trên: Reno Z CPH1979, ColorOS 7 / Android 10, build `CPH1979EX_11_C.21`.

## Cách dùng

1. Tải `RenoZ_Toolkit.bat` ở mục [**Releases**](https://github.com/hau2212/theMythOf-rootPhone/releases), đặt vào **một thư mục riêng**.
2. **Bấm đúp** file đó → hiện menu.
3. Dùng **↑↓ + Enter**, hoặc bấm thẳng số/chữ của mục.
4. Mỗi khi cần bạn thao tác (bấm phím trên điện thoại, cắm cáp…), script **kêu bíp** và hiện dòng vàng `>> BẠN LÀM:`.

Toolkit tự tạo các thư mục cạnh file `.bat`:

| Thư mục | Nội dung |
|---|---|
| `tools/` | công cụ tải về: mtkclient, adb, Magisk, Python riêng (nếu máy chưa có) |
| `backup/` | bản sao lưu phân vùng — **có IMEI, đừng chia sẻ, nên chép thêm ra chỗ khác** |
| `logs/` | nhật ký chạy (`toolkit.log`) — gửi kèm khi mở Issue |

## Root máy (mục 6)

Trình hướng dẫn 9 bước, bị dừng giữa chừng thì chạy lại sẽ hỏi chạy tiếp từ bước đang dở:

| Bước | Việc |
|---|---|
| 1 | Liệt kê những gì sẽ tải, hỏi đồng ý |
| 2 | Tải mtkclient, Python (nếu cần), thư viện, adb, cài driver **UsbDk** (Windows hỏi quyền Admin) |
| 3 | Nhận diện máy qua ADB, kiểm tra đúng CPH1979/MT6779, cảnh báo nếu còn đăng nhập Google/OPPO (khoá FRP) |
| 4 | **BROM**: đọc bảng phân vùng |
| 5 | **BROM**: sao lưu phân vùng quan trọng (nvram, nvdata, protect, seccfg, boot, lk…), kiểm tra đúng dung lượng, chỉ đọc lại phần thiếu |
| 6 | **BROM**: xoá `metadata`/`userdata` + `da seccfg unlock` |
| 7 | Android xác nhận bootloader đã mở (`verifiedbootstate=orange`) → cài Magisk → bạn vá `boot.img` trong app → tự kéo file đã vá về |
| 8 | **BROM**: ghi `boot` đã vá |
| 9 | Kiểm tra `su -c id` → `uid=0` |

**Cách vào BROM** (script nhắc lại mỗi lần): rút cáp → điện thoại tắt hẳn → nhấn Enter → khi thấy `Port - Hint` / dấu chấm `.....` thì **giữ Vol+ và Vol-** rồi cắm cáp → thấy `Device detected` thì thả tay → không chạm vào máy tới khi xong.

Cập nhật ColorOS qua OTA sẽ mất root → chọn mục 6, gõ `7` để root lại từ bước 7.

## Bắt request qua Burp (mục 1–5)

Đi đường **cáp USB** bằng `adb reverse`, không cần chung Wi-Fi, không cần sửa listener của Burp:

```
App trên điện thoại → proxy 127.0.0.1:8080 → (cáp USB, adb reverse) → Burp trên PC → mạng của PC (VPN…) → server
```

- **Mục 4 (làm 1 lần trên mỗi máy có Burp):** tự lấy CA từ `http://burp/cert`, tính tên `subject_hash_old` (giống `openssl x509 -subject_hash_old`), tạo **module Magisk** đưa CA vào `/system/etc/security/cacerts`, khởi động lại máy, bật proxy. Mỗi bản Burp có CA riêng → đổi sang PC khác thì chạy lại mục 4 trên PC đó.
- **Mục 1 / 2:** bật proxy khi cắm cáp, **tắt trước khi rút cáp** (không tắt thì điện thoại mất mạng).
- Dùng trên PC khác (vd PC công ty có VPN): chỉ cần chép **mỗi file `.bat`**. Lần đầu nó hỏi rồi tự tải adb; nếu mạng chặn tải thì chép thêm thư mục `platform-tools` đặt cạnh file `.bat`.

App **Flutter** hoặc có **SSL pinning** vẫn cần Frida/objection để vượt — toolkit chưa làm phần này.

## Xử lý lỗi thường gặp

| Hiện tượng | Cách xử lý |
|---|---|
| `Port - Hint` lặp mãi, không nhận máy | Máy chưa tắt hẳn hoặc chưa giữ đúng phím. Rút cáp, giữ nút nguồn 10 giây, thử giữ chỉ Vol+ hoặc chỉ Vol- |
| `Handshake failed` / `USBError(5, 'Input/Output Error')` | Kết nối USB chập chờn: đổi cổng (ưu tiên USB 2.0), đổi cáp, không chạm vào máy khi đang chạy. Thử lại là được, không có rủi ro |
| Treo ở `Trying fallback backend` | Đóng cửa sổ, rút cáp, giữ nút nguồn 10–15 giây, **khởi động lại Windows** (UsbDk mới cài cần restart), chạy lại |
| `Device is already unlocked` | Bootloader đã mở từ trước — bình thường, toolkit đi tiếp |
| `Đặt proxy chưa được (đang là: null)` | ColorOS chặn adb đổi cài đặt; toolkit tự thử lại bằng root. Nếu vẫn lỗi: Tùy chọn nhà phát triển → bật **Tắt giám sát quyền** |
| Kẹt logo sau khi ghi boot | Mục **7 – Cứu máy** ghi lại boot gốc từ `backup/` |

## Cách hoạt động của file `.bat`

`RenoZ_Toolkit.bat` là file "lai" batch + PowerShell: phần đầu (nằm trong `<# … #>`) là lệnh `cmd` gọi PowerShell đọc lại chính file này và chạy phần còn lại. Không cần cài gì trước, không cần đổi ExecutionPolicy của hệ thống (chỉ dùng `-ExecutionPolicy Bypass` cho riêng lần chạy đó).

## Ghi công

- [mtkclient](https://github.com/bkerler/mtkclient) — Bjoern Kerler (khai thác BROM MediaTek, đọc/ghi phân vùng)
- [Magisk](https://github.com/topjohnwu/Magisk) — topjohnwu
- [UsbDk](https://github.com/daynix/UsbDk) — Daynix
- [Android SDK Platform-Tools](https://developer.android.com/tools/releases/platform-tools) — Google

Toolkit chỉ tải các công cụ trên từ nguồn chính thức, không đóng gói lại.
