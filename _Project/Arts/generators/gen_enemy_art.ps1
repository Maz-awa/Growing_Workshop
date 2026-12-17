Add-Type -AssemblyName System.Drawing
$OUT = 'D:\Godot_Relay-snowfox_creation\godot_relay\_Project\Arts\enemies'
New-Item -ItemType Directory -Force -Path $OUT | Out-Null

function New-Canvas([int]$size) {
    $bmp = New-Object System.Drawing.Bitmap $size, $size
    $bmp.MakeTransparent()
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    return @{ Bitmap = $bmp; G = $g }
}
function Save-Canvas($canvas, [string]$name) {
    $canvas.G.Dispose()
    $canvas.Bitmap.Save((Join-Path $OUT ($name + '.png')))
    $canvas.Bitmap.Dispose()
    Write-Host "saved $name.png"
}
function Col([int]$r, [int]$gr, [int]$b, [int]$a = 255) {
    return [System.Drawing.Color]::FromArgb($a, $r, $gr, $b)
}
function Solid($color) { return [System.Drawing.SolidBrush]::new($color) }
function Pen($color, [float]$w) { return [System.Drawing.Pen]::new($color, $w) }
function FillEll($g, [float]$x, [float]$y, [float]$w, [float]$h, $color) {
    if ($w -le 0 -or $h -le 0 -or $color -eq $null -or -not ($color -is [System.Drawing.Color])) { Write-Host "BAD FillEll $x $y $w $h type=$($color.GetType().Name)" }
    $br = Solid $color; $g.FillEllipse($br, $x, $y, $w, $h); $br.Dispose()
}
function StrokeEll($g, [float]$x, [float]$y, [float]$w, [float]$h, $color, [float]$lw) {
    $pn = Pen $color $lw; $g.DrawEllipse($pn, $x, $y, $w, $h); $pn.Dispose()
}
function FillRect($g, [float]$x, [float]$y, [float]$w, [float]$h, $color) {
    $br = Solid $color; $g.FillRectangle($br, $x, $y, $w, $h); $br.Dispose()
}
function StrokeRect($g, [float]$x, [float]$y, [float]$w, [float]$h, $color, [float]$lw) {
    $pn = Pen $color $lw; $g.DrawRectangle($pn, $x, $y, $w, $h); $pn.Dispose()
}
function FillPts($g, [double[]]$coords, $color) {
    $pts = New-Object 'System.Collections.Generic.List[System.Drawing.PointF]'
    for ($i = 0; $i -lt $coords.Length; $i += 2) {
        $pts.Add([System.Drawing.PointF]::new([float]$coords[$i], [float]$coords[$i + 1]))
    }
    $br = Solid $color; $g.FillPolygon($br, $pts.ToArray()); $br.Dispose()
}
function StrokePts($g, [double[]]$coords, $color, [float]$lw) {
    $pts = New-Object 'System.Collections.Generic.List[System.Drawing.PointF]'
    for ($i = 0; $i -lt $coords.Length; $i += 2) {
        $pts.Add([System.Drawing.PointF]::new([float]$coords[$i], [float]$coords[$i + 1]))
    }
    $pn = Pen $color $lw; $g.DrawPolygon($pn, $pts.ToArray()); $pn.Dispose()
}
function FillPoly($g, [double[]]$coords, $color) { FillPts $g $coords $color }
function StrokePoly($g, [double[]]$coords, $color, [float]$lw) { StrokePts $g $coords $color $lw }
function Line($g, [float]$x1, [float]$y1, [float]$x2, [float]$y2, $color, [float]$lw) {
    $pn = Pen $color $lw; $g.DrawLine($pn, $x1, $y1, $x2, $y2); $pn.Dispose()
}
function Glow($g, [float]$cx, [float]$cy, [float]$radius, [int]$r, [int]$gr, [int]$b, [int]$alpha) {
    for ($i = 0; $i -lt 5; $i++) {
        $k = 1.0 - 0.16 * $i
        $a = [int]($alpha * (0.22 + 0.16 * $i) / 1.0)
        FillEll $g ($cx - $radius * $k) ($cy - $radius * $k) ($radius * 2 * $k) ($radius * 2 * $k) (Col $r $gr $b $a)
    }
}
function Eye($g, [float]$cx, [float]$cy, [float]$r, [int]$er, [int]$eg, [int]$eb) {
    FillEll $g ($cx - $r) ($cy - $r) ($r * 2) ($r * 2) (Col 8 10 18 255)
    FillEll $g ($cx - $r * 0.82) ($cy - $r * 0.82) ($r * 1.64) ($r * 1.64) (Col $er $eg $eb 255)
    FillEll $g ($cx - $r * 0.36) ($cy - $r * 0.36) ($r * 0.72) ($r * 0.72) (Col 255 250 235 255)
}

# ---------------- basic????????+ ??? + ???
$cv = New-Canvas 512; $g = $cv.G
Glow $g 256 256 190 110 170 255 90
FillPts $g @(256,54, 420,150, 420,362, 256,458, 92,362, 92,150) (Col 34 46 78 255)
StrokePts $g @(256,54, 420,150, 420,362, 256,458, 92,362, 92,150) (Col 8 10 18 255) 12
FillPts $g @(256,98, 376,166, 376,346, 256,414, 136,346, 136,166) (Col 70 96 140 255)
StrokePts $g @(256,98, 376,166, 376,346, 256,414, 136,346, 136,166) (Col 26 34 56 255) 5
# ???
FillPts $g @(92,210, 30,256, 92,302) (Col 56 78 118 255)
FillPts $g @(420,210, 482,256, 420,302) (Col 56 78 118 255)
Eye $g 256 232 62 255 86 70
FillRect $g 196 350 120 22 (Col 108 170 220 200)
Save-Canvas $cv 'basic_enemy'

# ---------------- small????????$cv = New-Canvas 512; $g = $cv.G
Glow $g 256 290 150 255 196 90 80
FillPts $g @(256,96, 380,376, 256,330, 132,376) (Col 150 108 34 255)
StrokePts $g @(256,96, 380,376, 256,330, 132,376) (Col 40 26 6 255) 11
FillPts $g @(256,154, 334,336, 256,308, 178,336) (Col 255 206 96 255)
Eye $g 256 272 38 255 196 80
Save-Canvas $cv 'small_enemy'

# ---------------- big????????+ 4 ???
$cv = New-Canvas 512; $g = $cv.G
Glow $g 256 256 200 255 90 70 95
FillRect $g 78 92 356 328 (Col 66 28 34 255)
StrokeRect $g 78 92 356 328 (Col 12 8 12 255) 16
FillRect $g 106 120 300 272 (Col 118 46 48 255)
StrokeRect $g 106 120 300 272 (Col 40 16 20 255) 5
# 4 ???
foreach ($cx in @(166, 346)) {
    foreach ($cy in @(178, 334)) {
        FillEll $g ($cx - 28) ($cy - 28) 56 56 (Col 14 10 14 255)
        FillEll $g ($cx - 15) ($cy - 15) 30 30 (Col 255 122 70 255)
    }
}
Eye $g 256 240 66 255 92 62
FillRect $g 150 402 212 16 (Col 255 150 90 190)
Save-Canvas $cv 'big_enemy'

# ---------------- kiter?????????????????$cv = New-Canvas 512; $g = $cv.G
Glow $g 256 256 195 170 110 255 85
FillEll $g 56 182 400 176 (Col 62 44 112 255)
StrokeEll $g 56 182 400 176 (Col 10 8 18 255) 13
FillEll $g 108 204 296 96 (Col 120 86 196 255)
StrokeEll $g 108 204 296 96 (Col 36 24 66 255) 5
FillEll $g 206 104 100 128 (Col 92 126 176 255)
StrokeEll $g 206 104 100 128 (Col 14 16 28 255) 10
Eye $g 256 182 36 176 128 255
foreach ($x in @(150, 256, 362)) { FillEll $g ($x - 11) 282 22 14 (Col 255 214 130 255) }
Save-Canvas $cv 'kiter_enemy'

# ---------------- dash???????????$cv = New-Canvas 512; $g = $cv.G
Glow $g 256 256 180 70 220 255 95
FillPts $g @(256,64, 396,256, 256,448, 116,256) (Col 20 74 102 255)
StrokePts $g @(256,64, 396,256, 256,448, 116,256) (Col 6 14 22 255) 12
FillPts $g @(256,124, 344,256, 256,388, 168,256) (Col 80 220 255 255)
FillPts $g @(256,176, 306,256, 256,336, 206,256) (Col 230 252 255 255)
# ??????????????FillPts $g @(44,214, 96,256, 44,298) (Col 120 236 255 220)
FillPts $g @(468,214, 416,256, 468,298) (Col 120 236 255 220)
Save-Canvas $cv 'dash_enemy'

# ---------------- rusher??????????????$cv = New-Canvas 512; $g = $cv.G
Glow $g 256 256 185 255 120 80 85
FillPts $g @(256,48, 430,416, 256,340, 82,416) (Col 150 46 24 255)
StrokePts $g @(256,48, 430,416, 256,340, 82,416) (Col 16 8 6 255) 14
FillPts $g @(256,120, 372,382, 256,318, 140,382) (Col 255 132 66 255)
StrokePts $g @(256,120, 372,382, 256,318, 140,382) (Col 76 24 8 255) 5
Eye $g 256 262 44 255 220 120
FillPts $g @(82,416, 130,352, 168,432) (Col 220 90 50 220)
FillPts $g @(430,416, 382,352, 344,432) (Col 220 90 50 220)
Save-Canvas $cv 'rusher_enemy'

# ---------------- splitter?????????
$cv = New-Canvas 512; $g = $cv.G
Glow $g 256 256 190 110 255 130 75
FillEll $g 96 96 320 320 (Col 28 84 54 255)
StrokeEll $g 96 96 320 320 (Col 8 22 14 255) 13
FillEll $g 146 146 220 220 (Col 70 168 96 255)
StrokeEll $g 146 146 220 220 (Col 16 50 30 255) 5
# ?????????????????FillEll $g 180 222 62 62 (Col 134 226 154 255)
FillEll $g 272 232 48 48 (Col 134 226 154 255)
StrokeEll $g 176 218 70 70 (Col 16 50 30 255) 5
StrokeEll $g 268 228 56 56 (Col 16 50 30 255) 5
Eye $g 256 160 28 255 250 160
Save-Canvas $cv 'splitter_enemy'

# ---------------- shard??????????????????
$cv = New-Canvas 512; $g = $cv.G
Glow $g 256 280 130 140 255 150 70
FillPts $g @(256,104, 380,392, 132,392) (Col 34 96 58 255)
StrokePts $g @(256,104, 380,392, 132,392) (Col 8 22 14 255) 12
FillPts $g @(256,190, 330,362, 182,362) (Col 96 204 120 255)
Eye $g 256 300 34 200 255 170
Save-Canvas $cv 'shard_enemy'

# ---------------- healer???????????$cv = New-Canvas 512; $g = $cv.G
Glow $g 256 256 190 90 255 190 85
FillEll $g 86 86 340 340 (Col 16 62 64 255)
StrokeEll $g 86 86 340 340 (Col 6 18 20 255) 14
FillEll $g 128 128 256 256 (Col 40 148 140 255)
StrokeEll $g 128 128 256 256 (Col 12 52 50 255) 5
# ??????
FillRect $g 212 150 88 212 (Col 235 255 246 255)
FillRect $g 150 212 212 88 (Col 235 255 246 255)
StrokeRect $g 212 150 88 212 (Col 16 64 58 255) 5
StrokeRect $g 150 212 212 88 (Col 16 64 58 255) 5
Eye $g 256 380 26 120 255 200
Save-Canvas $cv 'healer_enemy'

# ---------------- tutorial?????????
$cv = New-Canvas 512; $g = $cv.G
Glow $g 256 256 185 180 190 210 70
FillEll $g 76 76 360 360 (Col 40 46 60 255)
StrokeEll $g 76 76 360 360 (Col 8 10 16 255) 14
StrokeEll $g 126 126 260 260 (Col 220 226 240 255) 18
StrokeEll $g 176 176 160 160 (Col 220 226 240 255) 14
FillEll $g 224 224 64 64 (Col 255 150 80 255)
StrokeEll $g 224 224 64 64 (Col 40 22 10 255) 6
Save-Canvas $cv 'tutorial_enemy'
Write-Host 'ENEMY ART DONE'


