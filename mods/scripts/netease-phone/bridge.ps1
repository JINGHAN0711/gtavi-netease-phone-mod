$ErrorActionPreference = 'SilentlyContinue'

# Single-instance guard so only one bridge runs at a time
$createdNew = $false
$script:bridgeMutex = New-Object System.Threading.Mutex($true, 'Local\GTAVI_NetEase_Phone_Bridge', [ref]$createdNew)
if (-not $createdNew) { exit 0 }

$modDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$biliBridge = Join-Path (Split-Path -Parent $modDir) 'z-bilibili-phone\bili_bridge.ps1'
if (Test-Path $biliBridge) {
    Start-Process powershell.exe -ArgumentList '-STA','-WindowStyle','Hidden','-NoProfile','-ExecutionPolicy','Bypass','-File',"`"$biliBridge`"" -WindowStyle Hidden
}
$cmdFile = Join-Path $modDir 'cmd.txt'
$stateFile = Join-Path $modDir 'state.txt'
$apiBase = 'http://127.0.0.1:16380'

Add-Type -AssemblyName System.Drawing

function Make-RoundedCover($rawPath, $outPng) {
    try {
        $src = [System.Drawing.Image]::FromFile($rawPath)
        $bmp = New-Object System.Drawing.Bitmap(300, 300, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.Clear([System.Drawing.Color]::Transparent)
        $r = 32
        $path = New-Object System.Drawing.Drawing2D.GraphicsPath
        $path.AddArc(0, 0, $r*2, $r*2, 180, 90)
        $path.AddArc(300 - $r*2, 0, $r*2, $r*2, 270, 90)
        $path.AddArc(300 - $r*2, 300 - $r*2, $r*2, $r*2, 0, 90)
        $path.AddArc(0, 300 - $r*2, $r*2, $r*2, 90, 90)
        $path.CloseFigure()
        $g.SetClip($path)
        $g.DrawImage($src, 0, 0, 300, 300)
        $bmp.Save($outPng, [System.Drawing.Imaging.ImageFormat]::Png)
        $g.Dispose(); $bmp.Dispose(); $src.Dispose(); $path.Dispose()
    } catch {}
}

$lastTs = ''
$curVol = 70
$curPlaying = $false
$curPlaylistId = ''
$playlists = @()
$lastCoverId = ''
$curCoverFile = ''
$lastLrcId = ''
$origLrc = @()
$transLrc = @()
$everConnected = $false
$offlineCount = 0

function Parse-Lrc($lrcText) {
    $list = @()
    if (-not $lrcText) { return $list }
    foreach ($line in ($lrcText -split "`r?`n")) {
        $text = ($line -replace '\[[^\]]+\]', '').Trim()
        if (-not $text) { continue }
        $msMatches = [regex]::Matches($line, '\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]')
        foreach ($m in $msMatches) {
            $min = [int]$m.Groups[1].Value
            $sec = [int]$m.Groups[2].Value
            $fracStr = $m.Groups[3].Value
            $ms = 0
            if ($fracStr) {
                $ms = [int]($fracStr.PadRight(3, '0').Substring(0, 3))
            }
            $totalMs = ($min * 60 + $sec) * 1000 + $ms
            $list += [PSCustomObject]@{ ms = $totalMs; text = $text }
        }
    }
    return @($list | Sort-Object ms)
}

function Get-LrcLine($list, [int64]$posMs) {
    if (-not $list -or $list.Count -eq 0) { return '' }
    $best = ''
    foreach ($item in $list) {
        if ($item.ms -le ($posMs + 250)) { $best = $item.text } else { break }
    }
    return ($best -replace '\|', '/')
}

function Fetch-OfficialLyrics($trackId) {
    $script:origLrc = @()
    $script:transLrc = @()
    try {
        $url = "https://music.163.com/api/song/lyric?id=$trackId&lv=1&tv=1"
        $res = Invoke-RestMethod -Uri $url -Headers @{ 'User-Agent' = 'Mozilla/5.0'; 'Referer' = 'https://music.163.com/' } -TimeoutSec 4
        if ($res.lrc -and $res.lrc.lyric) {
            $script:origLrc = Parse-Lrc $res.lrc.lyric
        }
        if ($res.tlyric -and $res.tlyric.lyric) {
            $script:transLrc = Parse-Lrc $res.tlyric.lyric
        }
    } catch {}
}

function Post-Api($path, $bodyObj = $null) {
    try {
        $json = if ($null -ne $bodyObj) { $bodyObj | ConvertTo-Json -Compress } else { '{}' }
        Invoke-RestMethod -Uri "$apiBase$path" -Method POST -Body $json -ContentType 'application/json; charset=utf-8' -TimeoutSec 3 | Out-Null
    } catch {}
}

function Load-Playlists {
    try {
        $res = Invoke-RestMethod -Uri "$apiBase/api/playlists" -Method GET -TimeoutSec 3
        if ($res) { return @($res) }
    } catch {}
    return @()
}

while ($true) {
    $apiOnline = $false
    # 1. Poll live state + album cover + official lyrics from /api/state
    try {
        $st = Invoke-RestMethod -Uri "$apiBase/api/state" -Method GET -TimeoutSec 2
        if ($st) {
            $apiOnline = $true
            $everConnected = $true
            $offlineCount = 0
            $curPlaying = [bool]$st.playing
            if ($st.config -and $null -ne $st.config.volume) { $curVol = [int]$st.config.volume }
            if ($st.currentPlaylistId) { $curPlaylistId = "$($st.currentPlaylistId)" }

            if ($st.currentTrack -and $st.currentTrack.id -and $st.currentTrack.coverUrl) {
                $tid = "$($st.currentTrack.id)"
                if ($tid -ne $lastCoverId) {
                    $cName = "cover_r_${tid}.png"
                    $cPath = Join-Path $modDir $cName
                    if (-not (Test-Path $cPath)) {
                        $rawPath = Join-Path $modDir "cover_raw_${tid}.jpg"
                        $cUrl = "$($st.currentTrack.coverUrl)?param=300y300"
                        & curl.exe -fL -s --max-time 5 -o $rawPath $cUrl
                        if ((Test-Path $rawPath) -and (Get-Item $rawPath).Length -gt 1000) {
                            Make-RoundedCover $rawPath $cPath
                            Remove-Item $rawPath -Force -ErrorAction SilentlyContinue
                        }
                    }
                    if ((Test-Path $cPath) -and (Get-Item $cPath).Length -gt 1000) {
                        $lastCoverId = $tid
                        $curCoverFile = $cName
                        Get-ChildItem $modDir -Filter 'cover_*.png' | Sort-Object LastWriteTime -Descending | Select-Object -Skip 3 | Remove-Item -Force -ErrorAction SilentlyContinue
                        Get-ChildItem $modDir -Filter 'cover_*.jpg' | Remove-Item -Force -ErrorAction SilentlyContinue
                    }
                }
            }

            if ($st.currentTrack -and $st.currentTrack.id) {
                $tidLrc = "$($st.currentTrack.id)"
                if ($tidLrc -ne $lastLrcId) {
                    $lastLrcId = $tidLrc
                    Fetch-OfficialLyrics $tidLrc
                }
            }

            $statusStr = if ($st.playing) { 'PLAYING' } elseif ($st.paused) { 'PAUSED' } else { 'READY' }
            $trackStr  = if ($st.currentTrack -and $st.currentTrack.title)  { "$($st.currentTrack.title)"  -replace '\|','/' } else { '未选择歌曲' }
            $artistStr = if ($st.currentTrack -and $st.currentTrack.artist) { "$($st.currentTrack.artist)" -replace '\|','/' } else { '网易云音乐' }
            $listStr   = if ($st.currentPlaylistName) { "$($st.currentPlaylistName)" -replace '\|','/' } else { '默认歌单' }
            $volStr    = "${curVol}%"
            $posMs     = if ($null -ne $st.posMs) { [int64]$st.posMs } else { 0 }
            $durMs     = if ($null -ne $st.durMs -and $st.durMs -gt 0) { [int64]$st.durMs } elseif ($st.currentTrack -and $st.currentTrack.durationMs) { [int64]$st.currentTrack.durationMs } else { 0 }
            $curOrig   = if ($st.playing) { Get-LrcLine $origLrc $posMs } else { '' }
            $curTrans  = if ($st.playing) { Get-LrcLine $transLrc $posMs } else { '' }

            $line = "$statusStr|$trackStr|$artistStr|$listStr|$volStr|$curCoverFile|$posMs|$durMs|$curOrig|$curTrans"
            [System.IO.File]::WriteAllText($stateFile, $line, (New-Object System.Text.UTF8Encoding($false)))
        }
    } catch {}

    # Auto-exit cleanly when game (any launcher) closes
    if (-not $apiOnline) {
        $offlineCount++
        if ($everConnected -and $offlineCount -ge 5) {
            Stop-Process -Name 'NetEaseRadioWeb' -Force -ErrorAction SilentlyContinue
            exit 0
        }
        if (-not $everConnected -and $offlineCount -ge 60) {
            # Game never started NetEaseRadio within ~3 minutes -> exit cleanly
            exit 0
        }
    }

    # 2. Check for commands from in-game phone (cmd.txt)
    if ($apiOnline -and (Test-Path $cmdFile)) {
        $raw = (Get-Content $cmdFile -Raw).Trim()
        if ($raw -and $raw.Contains('|')) {
            $parts = $raw.Split('|', 2)
            $ts = $parts[0]; $cmd = $parts[1].Trim()
            if ($ts -ne $lastTs) {
                $lastTs = $ts
                switch ($cmd) {
                    'playpause' { Post-Api '/api/toggle' }
                    'next'      { Post-Api '/api/next' }
                    'prev'      { Post-Api '/api/prev' }
                    'volup'     {
                        $curVol = [Math]::Min(100, $curVol + 10)
                        Post-Api '/api/volume' @{ volume = $curVol }
                    }
                    'voldown'   {
                        $curVol = [Math]::Max(0, $curVol - 10)
                        Post-Api '/api/volume' @{ volume = $curVol }
                    }
                    'playlist'  {
                        if ($playlists.Count -eq 0) { $playlists = Load-Playlists }
                        if ($playlists.Count -gt 0) {
                            $idx = -1
                            for ($i = 0; $i -lt $playlists.Count; $i++) {
                                if ("$($playlists[$i].id)" -eq $curPlaylistId) { $idx = $i; break }
                            }
                            $nextPl = $playlists[($idx + 1) % $playlists.Count]
                            Post-Api '/api/playlist/load' @{ id = "$($nextPl.id)" }
                        }
                    }
                    'car_enter' { if (-not $curPlaying) { Post-Api '/api/toggle' } }
                    'car_exit'  { if ($curPlaying) { Post-Api '/api/toggle' } }
                }
            }
        }
    }

    if ($apiOnline) {
        Start-Sleep -Milliseconds 300
    } else {
        Start-Sleep -Milliseconds 1500
    }
}
