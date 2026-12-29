$ErrorActionPreference = 'SilentlyContinue'

# Single-instance guard
$createdNew = $false
$script:biliMutex = New-Object System.Threading.Mutex($true, 'Local\GTAVI_Bilibili_Phone_Bridge', [ref]$createdNew)
if (-not $createdNew) { exit 0 }

Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Net
[System.Windows.Forms.Application]::EnableVisualStyles()
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;
public class MciAudio {
    [DllImport("winmm.dll", CharSet = CharSet.Unicode)]
    public static extern int mciSendStringW(string cmd, StringBuilder ret, int retLen, IntPtr hwnd);
    public static string Send(string cmd) {
        var sb = new StringBuilder(256);
        mciSendStringW(cmd, sb, sb.Capacity, IntPtr.Zero);
        return sb.ToString();
    }
}
public class WinFocus {
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, IntPtr lpdwProcessId);
    [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint idAttach, uint idAttachTo, bool fAttach);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr hWnd);
    public static void ForceForeground(IntPtr hWnd) {
        if (hWnd == IntPtr.Zero) return;
        IntPtr fg = GetForegroundWindow();
        uint fgThread = GetWindowThreadProcessId(fg, IntPtr.Zero);
        uint curThread = GetCurrentThreadId();
        if (fgThread != curThread && fgThread != 0) {
            AttachThreadInput(curThread, fgThread, true);
            SetForegroundWindow(hWnd);
            BringWindowToTop(hWnd);
            AttachThreadInput(curThread, fgThread, false);
        } else {
            SetForegroundWindow(hWnd);
            BringWindowToTop(hWnd);
        }
    }
}
"@

$modDir     = Split-Path -Parent $MyInvocation.MyCommand.Path
$cmdFile    = Join-Path $modDir 'bcmd.txt'
$feedFile   = Join-Path $modDir 'feed.txt'
$pstateFile = Join-Path $modDir 'pstate.txt'
$memFile    = Join-Path $modDir 'bili_mem.txt'
$maskPFile  = Join-Path $modDir 'mask_p216.png'
$utf8NoBom  = New-Object System.Text.UTF8Encoding($false)

$ffmpeg = $null
$ffmpegCmd = Get-Command ffmpeg.exe -ErrorAction SilentlyContinue
if ($ffmpegCmd) { $ffmpeg = $ffmpegCmd.Source }
if (-not $ffmpeg) {
    foreach ($cand in @(
        (Join-Path $modDir 'ffmpeg.exe'),
        (Join-Path (Split-Path -Parent (Split-Path -Parent $modDir)) 'ffmpeg.exe'),
        'C:\ffmpeg\bin\ffmpeg.exe',
        'F:\oopz\oopz\ffmpeg.exe',
        'C:\Program Files (x86)\TRCCCAP\ffmpeg.exe'
    )) {
        if (Test-Path $cand) { $ffmpeg = $cand; break }
    }
}

# Ensure 216x384 rounded-corner alpha mask (r=10px, matches 0.016 phone corner radius) exists
function Ensure-PortraitMask {
    if (Test-Path $maskPFile) { return }
    try {
        $w = 216; $h = 384; $r = 10
        $bmp = New-Object System.Drawing.Bitmap($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $g.Clear([System.Drawing.Color]::Black)
        $brush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
        $path = New-Object System.Drawing.Drawing2D.GraphicsPath
        $path.AddArc(0, 0, $r*2, $r*2, 180, 90)
        $path.AddArc($w - $r*2, 0, $r*2, $r*2, 270, 90)
        $path.AddArc($w - $r*2, $h - $r*2, $r*2, $r*2, 0, 90)
        $path.AddArc(0, $h - $r*2, $r*2, $r*2, 90, 90)
        $path.CloseFigure()
        $g.FillPath($brush, $path)
        $bmp.Save($maskPFile, [System.Drawing.Imaging.ImageFormat]::Png)
        $brush.Dispose(); $path.Dispose(); $g.Dispose(); $bmp.Dispose()
    } catch {}
}
Ensure-PortraitMask

Get-ChildItem $modDir -Filter 'bf_*.raw' | Remove-Item -Force -ErrorAction SilentlyContinue
Get-ChildItem $modDir -Filter 'aud_seg_*.mp3' | Remove-Item -Force -ErrorAction SilentlyContinue

$headers = @{
    'User-Agent' = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36'
    'Referer'    = 'https://www.bilibili.com/'
}
$ffHeaders = "Referer: https://www.bilibili.com/`r`nUser-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64)`r`n"

$script:webSession    = $null
$script:sessionReady  = $false

function Ensure-BiliSession {
    if ($script:sessionReady -and $script:webSession) { return }
    try {
        $script:webSession = New-Object Microsoft.PowerShell.Commands.WebRequestSession
        $spi = Invoke-RestMethod -Uri "https://api.bilibili.com/x/frontend/finger/spi" -Headers $headers -WebSession $script:webSession -TimeoutSec 6
        if ($spi.code -eq 0 -and $spi.data -and $spi.data.b_3) {
            $script:webSession.Cookies.Add((New-Object System.Net.Cookie("buvid3", "$($spi.data.b_3)", "/", ".bilibili.com")))
            if ($spi.data.b_4) {
                $script:webSession.Cookies.Add((New-Object System.Net.Cookie("buvid4", "$($spi.data.b_4)", "/", ".bilibili.com")))
            }
            $script:sessionReady = $true
        }
    } catch {}
}

function Clean-HtmlTitle($s) {
    if (-not $s) { return '' }
    $noTags = "$s" -replace '<[^>]+>', ''
    $decoded = [System.Net.WebUtility]::HtmlDecode($noTags)
    return Clean-Str $decoded
}

function Parse-DurSec($dStr) {
    if (-not $dStr) { return 0 }
    $s = "$dStr".Trim()
    $n = 0
    if ([int]::TryParse($s, [ref]$n)) { return $n }
    $ps = $s.Split(':')
    if ($ps.Length -eq 2) {
        return ([int]$ps[0] * 60) + [int]$ps[1]
    } elseif ($ps.Length -eq 3) {
        return ([int]$ps[0] * 3600) + ([int]$ps[1] * 60) + [int]$ps[2]
    }
    return 0
}

$script:FPS              = 30
$script:VID_WIN_SEC      = 65
$script:AUD_WIN_SEC      = 180
$script:page             = 1
$script:savedPopularPage = 1
$script:searchQuery      = ''
$script:volPct           = 70

function Save-Memory {
    try {
        [System.IO.File]::WriteAllText($memFile, "$($script:page)|$($script:volPct)", $utf8NoBom)
    } catch {}
}

function Load-Memory {
    try {
        if (Test-Path $memFile) {
            $raw = (Get-Content $memFile -Raw).Trim()
            if ($raw) {
                $mp = $raw.Split('|')
                if ($mp.Length -ge 1) {
                    $p = 1
                    if ([int]::TryParse($mp[0], [ref]$p) -and $p -ge 1) {
                        $script:page = $p
                        $script:savedPopularPage = $p
                    }
                }
                if ($mp.Length -ge 2) {
                    $v = 70
                    if ([int]::TryParse($mp[1], [ref]$v)) { $script:volPct = [Math]::Max(0, [Math]::Min(100, $v)) }
                }
            }
        }
    } catch {}
}
Load-Memory

$script:feedItems     = @()
$script:mode          = 'FEED'
$script:curTitle      = ''
$script:curUp         = ''
$script:curBvid       = ''
$script:curCid        = ''
$script:curViews      = ''
$script:curDur        = 0
$script:curOrient     = 'L'   # 'L' = 320x180 BGRA (230400 B), 'P' = 216x384 rounded BGRA (331776 B)
$script:isPaused      = $false
$script:playId        = 0
$script:vidBaseSec    = 0
$script:audBaseSec    = 0
$script:audSegId      = 0
$script:maxReadyFrame = 0
$script:minKeptFrame  = 1
$script:statusMsg     = '就绪'
$script:lastTs        = ''
$script:ffProc        = $null
$script:curVideoUrl   = ''
$script:curAudioUrl   = ''

function Clean-Str($s) {
    if (-not $s) { return '' }
    return (("$s" -replace '\|', '/') -replace '[\r\n]+', ' ').Trim()
}

function Fmt-Views($n) {
    $v = [double]($n)
    if ($v -ge 10000) { return ("{0:N1}万" -f ($v / 10000.0)) }
    return "$n"
}

function Get-AudioPosMs {
    if ($script:mode -ne 'PLAYING') { return 0 }
    $msStr = [MciAudio]::Send("status biliaudio position")
    $ms = 0
    if ([int]::TryParse($msStr, [ref]$ms)) {
        return [Math]::Max(0, ($script:audBaseSec * 1000) + $ms)
    }
    return ($script:audBaseSec * 1000)
}

function Get-AudioRelMs {
    $msStr = [MciAudio]::Send("status biliaudio position")
    $ms = 0
    if ([int]::TryParse($msStr, [ref]$ms)) { return [Math]::Max(0, $ms) }
    return 0
}

function Get-AudioMode {
    if ($script:mode -ne 'PLAYING') { return 'stopped' }
    return ([MciAudio]::Send("status biliaudio mode")).Trim().ToLower()
}

function Update-ReadyFrames {
    if ($script:playId -le 0) { return }
    $prefix = Join-Path $modDir "bf_$($script:playId)_"
    $expectedLen = if ($script:curOrient -eq 'P') { 331776 } else { 230400 }

    while ($true) {
        $nextProbe = $script:maxReadyFrame + 2
        $pFile = "{0}{1:D5}.raw" -f $prefix, $nextProbe
        if ([System.IO.File]::Exists($pFile)) {
            $script:maxReadyFrame++
        } else {
            break
        }
    }
    if ($script:ffProc -and $script:ffProc.HasExited) {
        $lastProbe = $script:maxReadyFrame + 1
        $pFile = "{0}{1:D5}.raw" -f $prefix, $lastProbe
        if ([System.IO.File]::Exists($pFile) -and (Get-Item $pFile).Length -eq $expectedLen) {
            $script:maxReadyFrame = $lastProbe
        }
    }
}

function Cleanup-BehindFrames([int]$posMs) {
    if ($script:playId -le 0) { return }
    $curIdx = [int][Math]::Floor((($posMs - ($script:vidBaseSec * 1000)) * $script:FPS) / 1000.0) + 1
    $safeDeleteUpTo = $curIdx - 330
    if ($safeDeleteUpTo -gt $script:minKeptFrame) {
        $prefix = Join-Path $modDir "bf_$($script:playId)_"
        for ($f = $script:minKeptFrame; $f -le $safeDeleteUpTo; $f++) {
            $oldF = "{0}{1:D5}.raw" -f $prefix, $f
            if ([System.IO.File]::Exists($oldF)) {
                [System.IO.File]::Delete($oldF)
            }
        }
        $script:minKeptFrame = $safeDeleteUpTo + 1
    }
}

function Write-PState {
    $posMs  = Get-AudioPosMs
    $baseMs = $script:vidBaseSec * 1000
    $pFlag  = if ($script:isPaused) { '1' } else { '0' }
    # Format: mode|title|up|posMs|durSec|paused|volPct|playId|baseMs|maxReadyFrame|orient|statusMsg|page|ackTs|bvid|views|searchQuery
    $line = "$($script:mode)|$(Clean-Str $script:curTitle)|$(Clean-Str $script:curUp)|$posMs|$($script:curDur)|$pFlag|$($script:volPct)|$($script:playId)|$baseMs|$($script:maxReadyFrame)|$($script:curOrient)|$(Clean-Str $script:statusMsg)|$($script:page)|$($script:lastTs)|$($script:curBvid)|$(Clean-Str $script:curViews)|$(Clean-Str $script:searchQuery)"
    [System.IO.File]::WriteAllText($pstateFile, $line, $utf8NoBom)
}

function Stop-Ffmpeg {
    if ($script:ffProc) {
        if (-not $script:ffProc.HasExited) {
            try {
                $script:ffProc.Kill()
                $script:ffProc.WaitForExit(300) | Out-Null
            } catch {}
        }
        $script:ffProc.Dispose()
    }
    $script:ffProc = $null
}

function Start-VideoWindowProcess([int]$startSec) {
    Stop-Ffmpeg
    if (-not $ffmpeg -or -not $script:curVideoUrl) { return }
    $oldPlayId = $script:playId
    $script:playId++
    $script:vidBaseSec    = [Math]::Max(0, $startSec)
    $script:maxReadyFrame = 0
    $script:minKeptFrame  = 1

    $prefix = "bf_$($script:playId)_"
    if ($oldPlayId -gt 0) {
        Get-ChildItem $modDir -Filter "bf_${oldPlayId}_*.raw" | Remove-Item -Force -ErrorAction SilentlyContinue
    }
    Get-ChildItem $modDir -Filter 'bf_*.raw' | Where-Object { $_.Name -notlike "$prefix*" } | Remove-Item -Force -ErrorAction SilentlyContinue

    $outPattern = Join-Path $modDir "${prefix}%05d.raw"
    if ($script:curOrient -eq 'P' -and (Test-Path $maskPFile)) {
        $fc = "[0:v]fps=$($script:FPS),scale=216:384:force_original_aspect_ratio=decrease,pad=216:384:(ow-iw)/2:(oh-ih)/2:black,format=rgb24[v];[1:v]format=gray[m];[v][m]alphamerge,format=bgra"
        $args = "-y -loglevel quiet -threads 2 -headers `"$ffHeaders`" -ss $($script:vidBaseSec) -t $($script:VID_WIN_SEC) -i `"$($script:curVideoUrl)`" -i `"$maskPFile`" -filter_complex `"$fc`" -f image2 -c:v rawvideo -pix_fmt bgra `"$outPattern`""
    } else {
        $vf = "fps=$($script:FPS),scale=320:180:force_original_aspect_ratio=decrease,pad=320:180:(ow-iw)/2:(oh-ih)/2:black,format=bgra"
        $args = "-y -loglevel quiet -threads 2 -headers `"$ffHeaders`" -ss $($script:vidBaseSec) -t $($script:VID_WIN_SEC) -i `"$($script:curVideoUrl)`" -vf `"$vf`" -f image2 -c:v rawvideo -pix_fmt bgra `"$outPattern`""
    }

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $ffmpeg
    $psi.Arguments = $args
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $script:ffProc = [System.Diagnostics.Process]::Start($psi)
}

function Start-AudioSegment([int]$startSec, [int]$offsetMsInSeg = 0) {
    if (-not $ffmpeg -or -not $script:curAudioUrl) { return $false }
    [MciAudio]::Send("stop biliaudio") | Out-Null
    [MciAudio]::Send("close biliaudio") | Out-Null

    $script:audSegId++
    $script:audBaseSec = [Math]::Max(0, $startSec)
    $aFile = Join-Path $modDir "aud_seg_$($script:audSegId).mp3"
    Get-ChildItem $modDir -Filter 'aud_seg_*.mp3' | Where-Object { $_.FullName -ne $aFile } | Remove-Item -Force -ErrorAction SilentlyContinue

    $ffArgs = "-y -loglevel quiet -headers `"$ffHeaders`" -ss $($script:audBaseSec) -t $($script:AUD_WIN_SEC) -i `"$($script:curAudioUrl)`" -vn -c:a libmp3lame -q:a 6 `"$aFile`""
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $ffmpeg
    $psi.Arguments = $ffArgs
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $ap = [System.Diagnostics.Process]::Start($psi)
    while ($ap -and -not $ap.HasExited) {
        if (Check-ShouldAbortLoad) {
            try { $ap.Kill(); $ap.WaitForExit(200) | Out-Null } catch {}
            return $false
        }
        Update-ReadyFrames
        Start-Sleep -Milliseconds 25
    }
    if (-not (Test-Path $aFile) -or (Get-Item $aFile).Length -lt 800) {
        return $false
    }

    # Ensure initial ~12 video frames are ready too before starting audio so t=0 is synced
    for ($w = 0; $w -lt 35; $w++) {
        if (Check-ShouldAbortLoad) { return $false }
        Update-ReadyFrames
        if ($script:maxReadyFrame -ge 12 -or ($script:ffProc -and $script:ffProc.HasExited)) { break }
        Start-Sleep -Milliseconds 20
    }

    [MciAudio]::Send("open `"$aFile`" type mpegvideo alias biliaudio") | Out-Null
    [MciAudio]::Send("set biliaudio time format milliseconds") | Out-Null
    [MciAudio]::Send("setaudio biliaudio volume to $($script:volPct * 10)") | Out-Null
    if ($script:isPaused) {
        [MciAudio]::Send("seek biliaudio to $offsetMsInSeg") | Out-Null
    } else {
        [MciAudio]::Send("play biliaudio from $offsetMsInSeg") | Out-Null
    }
    return $true
}

function Resolve-StreamUrls($bvid, $cid, $fallbackOrient) {
    # 1. Primary: DASH (fnval=16) -> tiny 64kbps audio + 360p avc1 video, instant HTTP Range streaming for any length video!
    try {
        $apiDash = "https://api.bilibili.com/x/player/playurl?bvid=$bvid&cid=$cid&qn=16&fnval=16"
        $res = Invoke-RestMethod -Uri $apiDash -Headers $headers -TimeoutSec 7
        if ($res.code -eq 0 -and $res.data -and $res.data.dash -and $res.data.dash.video -and $res.data.dash.audio) {
            $vList = @($res.data.dash.video | Where-Object { $_.codecs -like 'avc1*' })
            if ($vList.Count -eq 0) { $vList = @($res.data.dash.video) }
            $vStream = $vList | Sort-Object bandwidth | Select-Object -First 1
            $aStream = @($res.data.dash.audio) | Sort-Object bandwidth | Select-Object -First 1
            $vUrl = if ($vStream.baseUrl) { $vStream.baseUrl } else { $vStream.base_url }
            $aUrl = if ($aStream.baseUrl) { $aStream.baseUrl } else { $aStream.base_url }
            if ($vUrl -and $aUrl) {
                $ori = $fallbackOrient
                if ($vStream.width -and $vStream.height) {
                    $ori = if ([int]$vStream.height -gt [int]$vStream.width) { 'P' } else { 'L' }
                }
                return [PSCustomObject]@{ vUrl = $vUrl; aUrl = $aUrl; orient = $ori }
            }
        }
    } catch {}

    # 2. Fallback: HTML5 progressive MP4 (fnval=1) streamed directly over HTTP via ffmpeg (no 43MB full curl download!)
    try {
        $apiHtml = "https://api.bilibili.com/x/player/playurl?bvid=$bvid&cid=$cid&qn=16&fnval=1&platform=html5&high_quality=1"
        $res2 = Invoke-RestMethod -Uri $apiHtml -Headers $headers -TimeoutSec 7
        if ($res2.code -eq 0 -and $res2.data -and $res2.data.durl -and $res2.data.durl.Count -gt 0) {
            $u = $res2.data.durl[0].url
            if ($u) {
                return [PSCustomObject]@{ vUrl = $u; aUrl = $u; orient = $fallbackOrient }
            }
        }
    } catch {}

    return $null
}

function Make-RoundedCover169($rawPath, $outPng) {
    try {
        $src = [System.Drawing.Image]::FromFile($rawPath)
        $bmp = New-Object System.Drawing.Bitmap(320, 180, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.Clear([System.Drawing.Color]::Transparent)

        $r = 20
        $path = New-Object System.Drawing.Drawing2D.GraphicsPath
        $path.AddArc(0, 0, $r*2, $r*2, 180, 90)
        $path.AddArc(320 - $r*2, 0, $r*2, $r*2, 270, 90)
        $path.AddLine(320, $r, 320, 180)
        $path.AddLine(320, 180, 0, 180)
        $path.CloseFigure()
        $g.SetClip($path)

        $bgBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 244, 238, 242))
        $g.FillRectangle($bgBrush, 0, 0, 320, 180)

        $sw = [double]$src.Width
        $sh = [double]$src.Height
        if ($sw -gt 0 -and $sh -gt 0) {
            $srcRatio = $sw / $sh
            if ($srcRatio -ge 1.15) {
                $scale = [Math]::Max(320.0 / $sw, 180.0 / $sh)
                $dw = [int]($sw * $scale)
                $dh = [int]($sh * $scale)
                $dx = [int]((320 - $dw) / 2)
                $dy = [int]((180 - $dh) / 2)
                $g.DrawImage($src, $dx, $dy, $dw, $dh)
            } else {
                $bgScale = 320.0 / $sw
                $bgH = [int]($sh * $bgScale)
                $g.DrawImage($src, 0, [int]((180 - $bgH) / 2), 320, $bgH)
                $dimBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(195, 250, 242, 246))
                $g.FillRectangle($dimBrush, 0, 0, 320, 180)
                $dimBrush.Dispose()

                $fitScale = 180.0 / $sh
                $fw = [int]($sw * $fitScale)
                $fx = [int]((320 - $fw) / 2)
                $g.DrawImage($src, $fx, 0, $fw, 180)
            }
        }

        $bmp.Save($outPng, [System.Drawing.Imaging.ImageFormat]::Png)
        $bgBrush.Dispose(); $g.Dispose(); $bmp.Dispose(); $src.Dispose(); $path.Dispose()
    } catch {}
}

function Load-Feed([int]$pn) {
    $script:statusMsg = "正在加载第 $pn 页..."
    Write-PState
    try {
        $url = "https://api.bilibili.com/x/web-interface/popular?ps=6&pn=$pn"
        $res = Invoke-RestMethod -Uri $url -Headers $headers -TimeoutSec 8
        if ($res.code -eq 0 -and $res.data -and $res.data.list) {
            $newItems = @()
            $lines = @()
            $idx = 0
            foreach ($v in $res.data.list) {
                $idx++
                $bvid  = "$($v.bvid)"
                $cid   = "$($v.cid)"
                $title = Clean-Str $v.title
                $up    = Clean-Str $v.owner.name
                $views = Fmt-Views $v.stat.view
                $dur   = [int]$v.duration

                $dw = if ($v.dimension -and $v.dimension.width)  { [int]$v.dimension.width }  else { 1920 }
                $dh = if ($v.dimension -and $v.dimension.height) { [int]$v.dimension.height } else { 1080 }
                if ($v.dimension -and $v.dimension.rotate -eq 1) { $t = $dw; $dw = $dh; $dh = $t }
                $orient = if ($dh -gt $dw) { 'P' } else { 'L' }

                $pic = "$($v.pic)"
                if ($pic -and -not $pic.StartsWith('http')) { $pic = "https:$pic" }
                $cName = "bc_${bvid}.png"
                $cPath = Join-Path $modDir $cName
                if (-not (Test-Path $cPath) -and $pic) {
                    $rawPath = Join-Path $modDir "braw_${bvid}.jpg"
                    & curl.exe -fL -s --max-time 5 -H "Referer: https://www.bilibili.com/" -o $rawPath "${pic}@480w.jpg"
                    if ((Test-Path $rawPath) -and (Get-Item $rawPath).Length -gt 500) {
                        Make-RoundedCover169 $rawPath $cPath
                        Remove-Item $rawPath -Force -ErrorAction SilentlyContinue
                    }
                }
                if (-not (Test-Path $cPath)) { $cName = '' }
                $newItems += [PSCustomObject]@{
                    idx=$idx; bvid=$bvid; cid=$cid; title=$title; up=$up; views=$views; dur=$dur; cover=$cName; orient=$orient
                }
                $lines += "$idx|$bvid|$cid|$title|$up|$views|$dur|$cName|$orient"
            }
            $script:feedItems = $newItems
            Get-ChildItem $modDir -Filter 'bcover*.png' | Remove-Item -Force -ErrorAction SilentlyContinue
            Get-ChildItem $modDir -Filter 'bc_*.png' | Sort-Object LastWriteTime -Descending | Select-Object -Skip 24 | Remove-Item -Force -ErrorAction SilentlyContinue
            [System.IO.File]::WriteAllText($feedFile, ($lines -join "`n"), $utf8NoBom)
            $script:statusMsg = "热门第 $pn 页"
        }
    } catch {
        $script:statusMsg = "加载失败，请重试"
    }
    Write-PState
}

function Load-Search([string]$kw, [int]$pn) {
    $kw = Clean-Str $kw
    if (-not $kw) { return }
    $script:searchQuery = $kw
    $script:page = [Math]::Max(1, $pn)
    $script:statusMsg = "正在搜索: $kw (第 $($script:page) 页)..."
    Write-PState

    Ensure-BiliSession
    try {
        $encKw = [Uri]::EscapeDataString($kw)
        $url = "https://api.bilibili.com/x/web-interface/search/type?search_type=video&keyword=$encKw&page=$($script:page)&page_size=6"
        $res = Invoke-RestMethod -Uri $url -Headers $headers -WebSession $script:webSession -TimeoutSec 8
        if ($res.code -eq 0 -and $res.data -and $res.data.result -and $res.data.result.Count -gt 0) {
            $newItems = @()
            $lines = @()
            $idx = 0
            foreach ($v in $res.data.result) {
                if (-not $v.bvid) { continue }
                $idx++
                if ($idx -gt 6) { break }
                $bvid  = "$($v.bvid)"
                $cid   = if ($v.cid) { "$($v.cid)" } else { '' }
                $title = Clean-HtmlTitle $v.title
                $up    = Clean-Str $v.author
                $views = Fmt-Views $v.play
                $dur   = Parse-DurSec $v.duration
                $orient = 'L'

                $pic = "$($v.pic)"
                if ($pic -and -not $pic.StartsWith('http')) { $pic = "https:$pic" }
                $cName = "bc_${bvid}.png"
                $cPath = Join-Path $modDir $cName
                if (-not (Test-Path $cPath) -and $pic) {
                    $rawPath = Join-Path $modDir "braw_${bvid}.jpg"
                    & curl.exe -fL -s --max-time 5 -H "Referer: https://www.bilibili.com/" -o $rawPath "${pic}@480w.jpg"
                    if ((Test-Path $rawPath) -and (Get-Item $rawPath).Length -gt 500) {
                        Make-RoundedCover169 $rawPath $cPath
                        Remove-Item $rawPath -Force -ErrorAction SilentlyContinue
                    }
                }
                if (-not (Test-Path $cPath)) { $cName = '' }
                $newItems += [PSCustomObject]@{
                    idx=$idx; bvid=$bvid; cid=$cid; title=$title; up=$up; views=$views; dur=$dur; cover=$cName; orient=$orient
                }
                $lines += "$idx|$bvid|$cid|$title|$up|$views|$dur|$cName|$orient"
            }
            if ($newItems.Count -gt 0) {
                $script:feedItems = $newItems
                Get-ChildItem $modDir -Filter 'bc_*.png' | Sort-Object LastWriteTime -Descending | Select-Object -Skip 30 | Remove-Item -Force -ErrorAction SilentlyContinue
                [System.IO.File]::WriteAllText($feedFile, ($lines -join "`n"), $utf8NoBom)
                $script:statusMsg = "搜索: $kw · 第 $($script:page) 页"
                Write-PState
                return
            }
        }
        $script:feedItems = @()
        [System.IO.File]::WriteAllText($feedFile, "", $utf8NoBom)
        $script:statusMsg = "未找到「$kw」相关视频"
    } catch {
        $script:statusMsg = "搜索请求失败，请重试"
    }
    Write-PState
}

function Show-BiliSearchPopup([string]$initialKw) {
    $gameHwnd = [WinFocus]::GetForegroundWindow()
    $script:mode = 'SEARCH_INPUT'
    $script:statusMsg = '请在屏幕中央搜索框输入...'
    Write-PState

    $pinkColor = [System.Drawing.Color]::FromArgb(251, 114, 153)
    $bgWhite   = [System.Drawing.Color]::FromArgb(255, 255, 255)
    $graySoft  = [System.Drawing.Color]::FromArgb(241, 242, 245)
    $darkText  = [System.Drawing.Color]::FromArgb(24, 25, 28)
    $subText   = [System.Drawing.Color]::FromArgb(120, 125, 133)

    $form = New-Object System.Windows.Forms.Form
    $form.Text = "哔哩哔哩 · 全站搜索"
    $form.Size = New-Object System.Drawing.Size(480, 178)
    $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
    $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
    $form.TopMost = $true
    $form.ShowInTaskbar = $false
    $form.BackColor = $bgWhite
    $form.Add_Paint({
        param($s, $e)
        $pen = New-Object System.Drawing.Pen($pinkColor, 3)
        $e.Graphics.DrawRectangle($pen, 1, 1, $s.Width - 3, $s.Height - 3)
        $pen.Dispose()
    })

    $hdr = New-Object System.Windows.Forms.Panel
    $hdr.SetBounds(2, 2, 476, 40)
    $hdr.BackColor = $pinkColor
    $form.Controls.Add($hdr)

    $lblTitle = New-Object System.Windows.Forms.Label
    $lblTitle.Text = "哔哩哔哩 · 搜索全站视频"
    $lblTitle.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 11, [System.Drawing.FontStyle]::Bold)
    $lblTitle.ForeColor = [System.Drawing.Color]::White
    $lblTitle.SetBounds(14, 9, 320, 24)
    $hdr.Controls.Add($lblTitle)

    $lblHint = New-Object System.Windows.Forms.Label
    $lblHint.Text = "支持中文输入法、大小写字母、BV号与粘贴  (Enter 搜索 / Esc 取消)"
    $lblHint.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 8.5)
    $lblHint.ForeColor = $subText
    $lblHint.SetBounds(18, 50, 444, 18)
    $form.Controls.Add($lblHint)

    $tb = New-Object System.Windows.Forms.TextBox
    $tb.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 13)
    $tb.ForeColor = $darkText
    $tb.SetBounds(18, 74, 444, 34)
    $tb.ImeMode = [System.Windows.Forms.ImeMode]::On
    $tb.Text = if ($initialKw) { $initialKw } else { "" }
    $form.Controls.Add($tb)

    $btnOk = New-Object System.Windows.Forms.Button
    $btnOk.Text = "搜 索 (Enter)"
    $btnOk.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 9.5, [System.Drawing.FontStyle]::Bold)
    $btnOk.SetBounds(342, 122, 120, 36)
    $btnOk.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $btnOk.FlatAppearance.BorderSize = 0
    $btnOk.BackColor = $pinkColor
    $btnOk.ForeColor = [System.Drawing.Color]::White
    $btnOk.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $form.Controls.Add($btnOk)

    $btnCancel = New-Object System.Windows.Forms.Button
    $btnCancel.Text = "取 消 (Esc)"
    $btnCancel.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 9.5)
    $btnCancel.SetBounds(228, 122, 104, 36)
    $btnCancel.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $btnCancel.FlatAppearance.BorderSize = 0
    $btnCancel.BackColor = $graySoft
    $btnCancel.ForeColor = $darkText
    $btnCancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $form.Controls.Add($btnCancel)

    $form.AcceptButton = $btnOk
    $form.CancelButton = $btnCancel

    $form.Add_Shown({
        [WinFocus]::ForceForeground($form.Handle)
        $form.Activate()
        $tb.Focus()
        $tb.SelectAll()
    })

    $dr = $form.ShowDialog()
    $kw = $tb.Text.Trim()
    $form.Dispose()

    if ($gameHwnd -ne [IntPtr]::Zero) {
        [WinFocus]::ForceForeground($gameHwnd)
    }
    Start-Sleep -Milliseconds 60

    $script:mode = 'FEED'
    if ($dr -eq [System.Windows.Forms.DialogResult]::OK -and $kw) {
        if (-not $script:searchQuery) {
            $script:savedPopularPage = $script:page
        }
        Load-Search $kw 1
    } else {
        $script:statusMsg = if ($script:searchQuery) { "搜索: $($script:searchQuery) · 第 $($script:page) 页" } else { "热门第 $($script:page) 页" }
        Write-PState
    }
}

function Stop-Playback([bool]$silent = $false) {
    Stop-Ffmpeg
    [MciAudio]::Send("stop biliaudio") | Out-Null
    [MciAudio]::Send("close biliaudio") | Out-Null
    $script:isPaused      = $false
    $script:maxReadyFrame = 0
    $script:minKeptFrame  = 1
    $script:curVideoUrl   = ''
    $script:curAudioUrl   = ''
    Get-ChildItem $modDir -Filter 'bf_*.raw' | Remove-Item -Force -ErrorAction SilentlyContinue
    if (-not $silent) {
        $script:mode = 'FEED'
        $script:statusMsg = if ($script:searchQuery) { "搜索: $($script:searchQuery) · 第 $($script:page) 页" } else { "热门第 $($script:page) 页" }
        Write-PState
    }
}

function Check-ShouldAbortLoad {
    if (-not (Test-Path $cmdFile)) { return $false }
    try {
        $raw = (Get-Content $cmdFile -Raw).Trim()
        if ($raw -and $raw.Contains('|')) {
            $parts = $raw.Split('|')
            $ts  = $parts[0]
            $cmd = $parts[1].Trim()
            if ($ts -ne $script:lastTs) {
                if ($cmd -eq 'stop') {
                    $script:lastTs = $ts
                    return $true
                }
                if ($cmd -in @('play', 'nextpage', 'prevpage', 'refresh', 'search', 'clearsearch')) {
                    return $true
                }
            }
        }
    } catch {}
    return $false
}

function Start-Playback($argParts) {
    $idx    = if ($argParts.Length -ge 1) { [int]$argParts[0] } else { 1 }
    $bvidIn = if ($argParts.Length -ge 2) { $argParts[1].Trim() } else { '' }
    $cidIn  = if ($argParts.Length -ge 3) { $argParts[2].Trim() } else { '' }
    $oriIn  = if ($argParts.Length -ge 4 -and $argParts[3].Trim()) { $argParts[3].Trim() } else { 'L' }

    $item = $null
    if ($bvidIn) {
        $item = $script:feedItems | Where-Object { $_.bvid -eq $bvidIn } | Select-Object -First 1
    }
    if (-not $item) {
        $item = $script:feedItems | Where-Object { $_.idx -eq $idx } | Select-Object -First 1
    }
    # Fallback via view API if feedItems was mid-reload so clicking NEVER silently drops back to menu!
    if (-not $item -and $bvidIn) {
        try {
            $vInfo = Invoke-RestMethod -Uri "https://api.bilibili.com/x/web-interface/view?bvid=$bvidIn" -Headers $headers -TimeoutSec 6
            if ($vInfo.code -eq 0 -and $vInfo.data) {
                $vd = $vInfo.data
                $item = [PSCustomObject]@{
                    idx    = $idx
                    bvid   = "$($vd.bvid)"
                    cid    = "$($vd.cid)"
                    title  = Clean-Str $vd.title
                    up     = Clean-Str $vd.owner.name
                    views  = Fmt-Views $vd.stat.view
                    dur    = [int]$vd.duration
                    orient = $oriIn
                }
            }
        } catch {}
    }
    if (-not $item) {
        if (-not $bvidIn -or -not $cidIn) { return }
        $item = [PSCustomObject]@{ idx=$idx; bvid=$bvidIn; cid=$cidIn; title=$bvidIn; up='Bilibili'; views=''; dur=0; orient=$oriIn }
    }

    # If cid is missing (e.g. search result card), fetch exact cid, duration, and portrait/landscape dimension from view API!
    if ($item -and (-not $item.cid -or $item.cid -eq '') -and $item.bvid) {
        try {
            $vInfo2 = Invoke-RestMethod -Uri "https://api.bilibili.com/x/web-interface/view?bvid=$($item.bvid)" -Headers $headers -TimeoutSec 6
            if ($vInfo2.code -eq 0 -and $vInfo2.data) {
                $vd2 = $vInfo2.data
                $item.cid = "$($vd2.cid)"
                if ($vd2.duration -gt 0) { $item.dur = [int]$vd2.duration }
                if ($vd2.dimension -and $vd2.dimension.width -and $vd2.dimension.height) {
                    $dw2 = [int]$vd2.dimension.width
                    $dh2 = [int]$vd2.dimension.height
                    if ($vd2.dimension.rotate -eq 1) { $t2 = $dw2; $dw2 = $dh2; $dh2 = $t2 }
                    $item.orient = if ($dh2 -gt $dw2) { 'P' } else { 'L' }
                }
            }
        } catch {}
    }

    Stop-Playback $true
    $script:mode      = 'LOADING'
    $script:curTitle  = $item.title
    $script:curUp     = $item.up
    $script:curBvid   = $item.bvid
    $script:curCid    = $item.cid
    $script:curViews  = $item.views
    $script:curDur    = $item.dur
    $script:curOrient = $item.orient
    $script:isPaused  = $false
    $script:statusMsg = '正在连接 B 站流媒体...'
    Write-PState

    if (-not $ffmpeg) {
        $script:statusMsg = '未找到 ffmpeg 解码器 (按 B 返回)'
        Write-PState
        return
    }

    $streams = Resolve-StreamUrls $item.bvid $item.cid $item.orient
    if (Check-ShouldAbortLoad) { Stop-Playback; return }

    if (-not $streams) {
        # Stay on LOADING view with clear message instead of flashing back to menu!
        $script:statusMsg = '该视频受大会员/版权限制 (按 B 返回)'
        Write-PState
        return
    }

    $script:curVideoUrl = $streams.vUrl
    $script:curAudioUrl = $streams.aUrl
    $script:curOrient   = $streams.orient
    $script:statusMsg   = '正在高速缓冲首帧...'
    Write-PState

    # Launch video frame stream & audio segment stream IN PARALLEL over HTTP (~0.8s total regardless of video duration!)
    Start-VideoWindowProcess 0
    $okStart = Start-AudioSegment 0 0
    if (Check-ShouldAbortLoad) { Stop-Playback; return }

    if ($okStart) {
        $script:mode      = 'PLAYING'
        $script:statusMsg = '正在播放'
        Update-ReadyFrames
        Write-PState
        return
    }

    Stop-Ffmpeg
    $script:statusMsg = '流媒体缓冲超时，请按 B 返回重试'
    Write-PState
}

# Initial feed load from remembered page
Load-Feed $script:page

$tickCount = 0
$gameSeen  = $false
while ($true) {
    $tickCount++

    if ($script:mode -eq 'PLAYING') {
        Update-ReadyFrames
        $posMs  = Get-AudioPosMs
        $posSec = [int]($posMs / 1000)
        $mciMode = Get-AudioMode

        # Seamless rollover of 180s audio segment on >3min videos
        if (-not $script:isPaused -and ($posSec - $script:audBaseSec) -ge ($script:AUD_WIN_SEC - 5) -and ($script:curDur -eq 0 -or $posSec -lt ($script:curDur - 3))) {
            Start-VideoWindowProcess ([Math]::Max(0, $posSec - 1))
            Start-AudioSegment $posSec 0 | Out-Null
            $posMs  = Get-AudioPosMs
            $posSec = [int]($posMs / 1000)
            $mciMode = Get-AudioMode
        }

        # Detect natural end-of-video
        if (-not $script:isPaused -and $mciMode -eq 'stopped' -and $script:curDur -gt 0 -and $posSec -ge ($script:curDur - 3)) {
            $script:isPaused = $true
            $script:statusMsg = '播放结束'
        }

        # Seamless rollover of 65s video frame window
        if (-not $script:isPaused -and ($posSec - $script:vidBaseSec) -ge ($script:VID_WIN_SEC - 10) -and ($script:curDur -eq 0 -or $posSec -lt ($script:curDur - 2))) {
            Start-VideoWindowProcess ([Math]::Max(0, $posSec - 2))
        }

        if (($tickCount % 15) -eq 0) {
            Cleanup-BehindFrames $posMs
        }

        Write-PState
    }

    if (Test-Path $cmdFile) {
        $raw = (Get-Content $cmdFile -Raw).Trim()
        if ($raw -and $raw.Contains('|')) {
            $parts = $raw.Split('|')
            $ts  = $parts[0]
            $cmd = $parts[1].Trim()
            $arg = if ($parts.Length -ge 3) { $parts[2].Trim() } else { '' }
            if ($ts -ne $script:lastTs) {
                $script:lastTs = $ts
                switch ($cmd) {
                    'refresh'   {
                        if ($script:searchQuery) { Load-Search $script:searchQuery $script:page } else { Load-Feed $script:page }
                    }
                    'firstpage' {
                        $script:searchQuery = ''
                        $script:page = 1
                        $script:savedPopularPage = 1
                        Save-Memory
                        Load-Feed 1
                    }
                    'prompt_search' {
                        $initKw = ($parts[2..($parts.Length - 1)] -join '/').Trim()
                        Show-BiliSearchPopup $initKw
                    }
                    'search'    {
                        $kw = ($parts[2..($parts.Length - 1)] -join '/').Trim()
                        if ($kw) {
                            if (-not $script:searchQuery) {
                                $script:savedPopularPage = $script:page
                            }
                            Load-Search $kw 1
                        }
                    }
                    'clearsearch' {
                        if ($script:searchQuery) {
                            $script:searchQuery = ''
                            $script:page = [Math]::Max(1, $script:savedPopularPage)
                            Load-Feed $script:page
                        }
                    }
                    'nextpage'  {
                        $script:page++
                        if ($script:searchQuery) {
                            Load-Search $script:searchQuery $script:page
                        } else {
                            $script:savedPopularPage = $script:page
                            Save-Memory
                            Load-Feed $script:page
                        }
                    }
                    'prevpage'  {
                        if ($script:page -gt 1) {
                            $script:page--
                            if ($script:searchQuery) {
                                Load-Search $script:searchQuery $script:page
                            } else {
                                $script:savedPopularPage = $script:page
                                Save-Memory
                                Load-Feed $script:page
                            }
                        }
                    }
                    'setpage'   {
                        $targetP = 1
                        if ([int]::TryParse($arg, [ref]$targetP) -and $targetP -ge 1 -and $targetP -ne $script:page) {
                            $script:page = $targetP
                            Save-Memory
                            Load-Feed $script:page
                        }
                    }
                    'pause_only' {
                        if ($script:mode -eq 'PLAYING' -and -not $script:isPaused) {
                            [MciAudio]::Send("pause biliaudio") | Out-Null
                            $script:isPaused = $true
                            $script:statusMsg = '已暂停'
                            Write-PState
                        }
                    }
                    'play'     {
                        $rest = if ($parts.Length -ge 3) { $parts[2..($parts.Length - 1)] } else { @('1') }
                        Start-Playback $rest
                    }
                    'stop'     { Stop-Playback }
                    'toggle'   {
                        if ($script:mode -eq 'PLAYING') {
                            if ($script:isPaused) {
                                $curMs = Get-AudioPosMs
                                $mMode = Get-AudioMode
                                if ($script:curDur -gt 0 -and $curMs -ge (($script:curDur - 3) * 1000)) {
                                    Start-VideoWindowProcess 0
                                    Start-AudioSegment 0 0 | Out-Null
                                } elseif ($mMode -eq 'paused') {
                                    [MciAudio]::Send("resume biliaudio") | Out-Null
                                } else {
                                    $relMs = $curMs - ($script:audBaseSec * 1000)
                                    if ($relMs -ge 0 -and $relMs -lt (($script:AUD_WIN_SEC - 4) * 1000)) {
                                        [MciAudio]::Send("play biliaudio from $relMs") | Out-Null
                                    } else {
                                        $curSec = [int]($curMs / 1000)
                                        Start-VideoWindowProcess ([Math]::Max(0, $curSec - 1))
                                        Start-AudioSegment $curSec 0 | Out-Null
                                    }
                                }
                                $script:isPaused = $false
                                $script:statusMsg = '正在播放'
                            } else {
                                [MciAudio]::Send("pause biliaudio") | Out-Null
                                $script:isPaused = $true
                                $script:statusMsg = '已暂停'
                            }
                            Write-PState
                        }
                    }
                    'seek'     {
                        if ($script:mode -eq 'PLAYING') {
                            $deltaMs = [int]$arg * 1000
                            $maxMs   = if ($script:curDur -gt 0) { $script:curDur * 1000 } else { 36000000 }
                            $nextMs  = [Math]::Max(0, [Math]::Min($maxMs, (Get-AudioPosMs) + $deltaMs))
                            $nextSec = [int]($nextMs / 1000)

                            # Refresh stream URLs if expired; check if target is within current video window & audio segment
                            $loadedMinVidSec = $script:vidBaseSec + [int](($script:minKeptFrame - 1) / $script:FPS)
                            $needNewVid = ($nextSec -lt $loadedMinVidSec -or $nextSec -gt ($script:vidBaseSec + $script:VID_WIN_SEC - 6))
                            $needNewAud = ($nextSec -lt $script:audBaseSec -or $nextSec -gt ($script:audBaseSec + $script:AUD_WIN_SEC - 6))

                            if ($needNewVid) {
                                Start-VideoWindowProcess ([Math]::Max(0, $nextSec - 1))
                            }
                            if ($needNewAud) {
                                Start-AudioSegment $nextSec 0 | Out-Null
                            } else {
                                $relMs = [Math]::Max(0, $nextMs - ($script:audBaseSec * 1000))
                                if ($script:isPaused) {
                                    [MciAudio]::Send("seek biliaudio to $relMs") | Out-Null
                                } else {
                                    [MciAudio]::Send("play biliaudio from $relMs") | Out-Null
                                }
                            }
                            Update-ReadyFrames
                            Write-PState
                        }
                    }
                    'vol'      {
                        $script:volPct = [Math]::Max(0, [Math]::Min(100, $script:volPct + [int]$arg))
                        [MciAudio]::Send("setaudio biliaudio volume to $($script:volPct * 10)") | Out-Null
                        Save-Memory
                        Write-PState
                    }
                }
            }
        }
    }

    if (($tickCount % 25) -eq 0) {
        $gp = Get-Process -Name 'vodka-continued','vodka-native' -ErrorAction SilentlyContinue
        if ($gp) {
            $gameSeen = $true
        } elseif ($gameSeen) {
            Stop-Playback
            exit 0
        }
    }

    if ($script:mode -eq 'PLAYING' -and -not $script:isPaused) {
        Start-Sleep -Milliseconds 90
    } else {
        Start-Sleep -Milliseconds 140
    }
}
