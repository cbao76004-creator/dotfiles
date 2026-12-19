function wall --description 'Hình nền động bằng mpvpaper: wall <file video> | wall stop'
    if test (count $argv) -eq 0
        echo "Dùng: wall <file video>   đặt video làm hình nền (lặp, không tiếng)"
        echo "      wall stop           tắt hình nền động, về hình nền Caelestia"
        echo "      wall restore        chạy lại video lần trước (tự gọi khi khởi động)"
        return 1
    end

    set -l state $HOME/.local/state/wall/current
    set -l shellcfg $HOME/.config/caelestia/shell.json

    if not command -q mpvpaper
        echo "Chưa cài mpvpaper: sudo pacman -S mpvpaper" >&2
        return 1
    end

    if test "$argv[1]" = stop
        pkill -x mpvpaper; and echo "Đã tắt hình nền động"
        rm -f $state
        _wall_caelestia_bg $shellcfg true
        return 0
    end

    set -l restoring 0
    if test "$argv[1]" = restore
        set restoring 1
        test -f $state; or return 0
        set argv (cat $state)
    end

    set -l file (path resolve -- $argv[1])
    if not test -f "$file"
        echo "Không thấy file: $argv[1]" >&2
        return 1
    end

    # Video lớn hơn màn hình 2K -> tự đổi xuống 1440p (đỡ ~600MB VRAM so với 4K).
    # Bản đã đổi lưu ở ~/.local/share/wall/, file gốc giữ nguyên, lần sau dùng lại.
    if test $restoring = 0
        set -l small (_wall_downscale $file)
        and set file $small
    end

    # Tắt hình nền động cũ (nếu có)
    pkill -x mpvpaper; and sleep 0.3

    # Tắt hình nền tĩnh của Caelestia: lớp của nó thành trong suốt,
    # nên đồng hồ / visualiser vẫn hiện đè lên video
    _wall_caelestia_bg $shellcfg false

    # -p: tự dừng khi bị cửa sổ che hết (đỡ tốn GPU lúc chơi game)
    command mpvpaper -p -l background \
        -o "no-audio loop panscan=1.0 hwdec=auto" \
        ALL "$file" &>/dev/null &
    disown

    # Ghi nhớ để lần khởi động sau chạy lại
    mkdir -p (path dirname $state)
    echo $file >$state

    # Lấy một khung hình của video để Caelestia đổi màu theo
    # (khi đang dùng bảng màu "dynamic"). Lúc khởi động thì màu đã lưu sẵn, bỏ qua.
    if test $restoring = 0; and command -q ffmpeg
        set -l frame (path dirname $state)/frame.jpg
        ffmpeg -loglevel error -y -ss 3 -i "$file" -frames:v 1 -q:v 2 $frame
        or ffmpeg -loglevel error -y -i "$file" -frames:v 1 -q:v 2 $frame
        and caelestia wallpaper -N -f $frame
    end

    echo "Hình nền: "(path basename -- $file)
end

# Bật/tắt background.wallpaperEnabled trong shell.json của Caelestia (giữ nguyên phần còn lại)
function _wall_caelestia_bg -a cfg value
    python3 -I -c '
import json, os, sys
p, v = sys.argv[1], sys.argv[2] == "true"
try:
    c = json.load(open(p))
except (FileNotFoundError, ValueError):
    c = {}
bg = c.setdefault("background", {})
if bg.get("wallpaperEnabled", True) == v:
    sys.exit()
bg["wallpaperEnabled"] = v
os.makedirs(os.path.dirname(p), exist_ok=True)
json.dump(c, open(p, "w"), indent=4)
' $cfg $value
end

# In ra đường dẫn bản 1440p nếu video lớn hơn 2560x1440 (đổi nếu chưa có),
# trả về lỗi nếu video đã đủ nhỏ hoặc đổi thất bại (khi đó dùng file gốc).
function _wall_downscale -a src
    set -l maxw 2560
    set -l maxh 1440

    set -l dims (ffprobe -v error -select_streams v:0 \
        -show_entries stream=width,height -of csv=p=0:s=x -- $src)
    or return 1
    set -l wh (string split x -- $dims)
    if test (count $wh) -ne 2; or begin; test $wh[1] -le $maxw; and test $wh[2] -le $maxh; end
        return 1
    end

    set -l dir $HOME/.local/share/wall
    set -l out $dir/(path change-extension '' (path basename -- $src)).1440p.mp4
    if test -f $out
        echo $out
        return 0
    end

    mkdir -p $dir
    echo "Video $dims lớn hơn 2K, đang đổi xuống 1440p (chờ chút)..." >&2
    # increase: phủ kín 2560x1440 rồi để mpvpaper (panscan) cắt phần thừa,
    # trunc: kích thước chẵn (libx264 bắt buộc)
    if ffmpeg -hide_banner -loglevel error -y -i $src \
            -vf "scale=$maxw:$maxh:force_original_aspect_ratio=increase:flags=lanczos,scale=trunc(iw/2)*2:trunc(ih/2)*2" \
            -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p -an -movflags +faststart $out.tmp.mp4
        mv $out.tmp.mp4 $out
        echo "Đã lưu bản 1440p: $out" >&2
        echo $out
        return 0
    end
    rm -f $out.tmp.mp4
    echo "Đổi độ phân giải thất bại, dùng video gốc" >&2
    return 1
end
