-- Phím tắt GNOME (Nobara) không có biến sẵn trong Caelestia. Nạp sau cùng.

-- Phím tắt tự tạo trong GNOME
hl.bind("SUPER + SHIFT + L", hl.dsp.exec_cmd("steam"))
hl.bind("CTRL + SHIFT + Escape", hl.dsp.exec_cmd("missioncenter"))

-- Super+Home: về workspace 1, Super+Shift+Home: đưa cửa sổ về workspace 1
hl.bind("SUPER + Home", hl.dsp.focus({ workspace = 1 }))
hl.bind("SUPER + SHIFT + Home", hl.dsp.window.move({ workspace = 1 }))

-- Gõ tiếng Việt: fcitx5 + Unikey (cấu hình chép từ Nobara: Ctrl+Space bật/tắt, Super+Space đổi nhóm)
hl.env("XMODIFIERS", "@im=fcitx")
hl.env("QT_IM_MODULE", "fcitx")
hl.on("hyprland.start", function()
    hl.exec_cmd("fcitx5 -d --replace")
end)

-- Màn hình chính (AG2717QS1 trên DP-2): ép 2560x1440 @ 170Hz
hl.monitor({
    output   = "DP-2",
    mode     = "2560x1440@170",
    position = "0x0",
    scale    = 1,
})

-- Hình nền động: chạy lại video đặt bằng lệnh `wall` lần trước
hl.on("hyprland.start", function()
    hl.exec_cmd("fish -c 'wall restore'")
    -- Tự tắt hình nền động khi chơi CS2 / Silver Palace (đỡ tốn VRAM)
    hl.exec_cmd("/home/USER/.local/bin/gamewall-watch")
end)

-- Widget riêng: thời tiết + dynamic island (~/.config/quickshell/widgets/)
hl.on("hyprland.start", function()
    hl.exec_cmd("qs -c widgets -n -d")
end)

-- Ctrl+Super+Shift+R: đổi từ "tắt shell" thành "khởi động lại shell" (tránh lỡ tay mất thanh bar)
hl.unbind("CTRL + SUPER + SHIFT + R")
hl.bind("CTRL + SUPER + SHIFT + R", hl.dsp.exec_cmd("caelestia shell -r -d"), { release = true })

-- Kính mờ (frosted glass) cho cửa sổ trong suốt như ghostty:
-- noise = hạt nhám của kính, brightness < 1 cho nền tối lại để chữ dễ đọc
hl.config({
    decoration = {
        blur = {
            noise      = 0.035,
            vibrancy   = 0.2,
            brightness = 0.85,
            contrast   = 1.0,
        },
    },
})

-- Kính mờ cho dynamic island (nền island đặc 50%). ignore_alpha: chỉ làm mờ
-- chỗ có hình island, không làm mờ phần trong suốt xung quanh của cửa sổ island.
hl.layer_rule({ match = { namespace = "dynamic-island" }, blur = true, ignore_alpha = 0.2 })

-- Animation nhanh hơn (~0.6x thời gian gốc của Caelestia). Gốc: hyprland/animations.lua
hl.animation({ leaf = "layersIn",    enabled = true, speed = 3,   bezier = "emphasizedDecel", style = "slide" })
hl.animation({ leaf = "layersOut",   enabled = true, speed = 2.5, bezier = "emphasizedAccel", style = "slide" })
hl.animation({ leaf = "fadeLayers",  enabled = true, speed = 3,   bezier = "standard" })
hl.animation({ leaf = "windowsIn",   enabled = true, speed = 3,   bezier = "emphasizedDecel" })
hl.animation({ leaf = "windowsOut",  enabled = true, speed = 2,   bezier = "emphasizedAccel" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 3.5, bezier = "standard" })
hl.animation({ leaf = "workspaces",  enabled = true, speed = 3,   bezier = "standard" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 2.5, bezier = "specialWorkSwitch", style = "slidefadevert 15%" })
hl.animation({ leaf = "fade",        enabled = true, speed = 3.5, bezier = "standard" })
hl.animation({ leaf = "fadeDim",     enabled = true, speed = 3.5, bezier = "standard" })
hl.animation({ leaf = "border",      enabled = true, speed = 3.5, bezier = "standard" })

-- Ngày/tháng/thứ hiển thị tiếng Anh (đồng hồ desktop Caelestia đọc LC_TIME; hệ thống đang để vi_VN)
hl.env("LC_TIME", "en_GB.UTF-8")

-- Overview (~/.config/quickshell/widgets/Overview.qml): Super+Tab mở lưới workspace + ô tìm kiếm.
-- Trước đây Super+Tab = chuyển cửa sổ (giống Alt+Tab, vẫn còn ở Alt+Tab).
hl.unbind("SUPER + TAB")
hl.bind("SUPER + TAB", hl.dsp.exec_cmd("qs -c widgets ipc call overview toggle"))

-- Ctrl+Super+lăn chuột: nhảy 1 workspace (mặc định Caelestia là nhảy cả nhóm 10)
hl.unbind("CTRL + SUPER + mouse_down")
hl.unbind("CTRL + SUPER + mouse_up")
hl.bind("CTRL + SUPER + mouse_down", hl.dsp.focus({ workspace = "+1" }))
hl.bind("CTRL + SUPER + mouse_up", hl.dsp.focus({ workspace = "-1" }))

-- Overview: kính mờ chỉ ở khung workspace / kết quả (nền khung 55%, phần trong suốt xung quanh không mờ).
-- no_anim: animation mở/đóng do Overview.qml tự làm (đường cong giống Caelestia), tránh chồng hiệu ứng.
hl.layer_rule({ match = { namespace = "overview" }, blur = true, ignore_alpha = 0.3, no_anim = true })

-- Thẻ ngày tháng (DateCard.qml): kính mờ phía sau thẻ
hl.layer_rule({ match = { namespace = "date-widget" }, blur = true, ignore_alpha = 0.3 })

-- Shift+Print: chụp toàn màn hình, tự lưu ~/Pictures/Camera (+ clipboard). Thay cho "caelestia screenshot" (chỉ lưu tạm).
hl.unbind("SHIFT + Print")
hl.bind("SHIFT + Print", hl.dsp.exec_cmd("/home/USER/.local/bin/screenshot-full"), { locked = true })

