Add-Type -AssemblyName System.Drawing
$ErrorActionPreference = 'Stop'

$outDir = 'D:\Godot_Relay-snowfox_creation\godot_relay\_Project\Arts\rafts'
if (-not (Test-Path $outDir)) { New-Item -ItemType Directory -Path $outDir | Out-Null }

$script:G = $null
$script:BMP = $null

function C([int]$r, [int]$g, [int]$b, [int]$a = 255) {
    return [System.Drawing.Color]::FromArgb($a, $r, $g, $b)
}
function Pt([double]$x, [double]$y) {
    return [System.Drawing.PointF]::new([single]$x, [single]$y)
}
function Begin-Tex([int]$w, [int]$h) {
    $script:BMP = [System.Drawing.Bitmap]::new($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $script:G = [System.Drawing.Graphics]::FromImage($script:BMP)
    $G.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $G.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $G.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
    $G.Clear([System.Drawing.Color]::Transparent)
}
function Save-Tex([string]$name) {
    $G.Dispose()
    $script:BMP.Save((Join-Path $outDir $name), [System.Drawing.Imaging.ImageFormat]::Png)
    $script:BMP.Dispose()
    $script:G = $null
    $script:BMP = $null
    Write-Host "saved $name"
}
function RRPath([double]$x, [double]$y, [double]$w, [double]$h, [double]$r) {
    if ($r -gt [Math]::Min($w, $h) / 2) { $r = [Math]::Min($w, $h) / 2 }
    $d = $r * 2
    $p = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $p.AddArc([single]$x, [single]$y, [single]$d, [single]$d, [single]180, [single]90)
    $p.AddArc([single]($x + $w - $d), [single]$y, [single]$d, [single]$d, [single]270, [single]90)
    $p.AddArc([single]($x + $w - $d), [single]($y + $h - $d), [single]$d, [single]$d, [single]0, [single]90)
    $p.AddArc([single]$x, [single]($y + $h - $d), [single]$d, [single]$d, [single]90, [single]90)
    $p.CloseFigure()
    return $p
}
function FillRP([double]$x, [double]$y, [double]$w, [double]$h, [double]$r, $brush) {
    $p = RRPath $x $y $w $h $r
    $G.FillPath($brush, $p)
    $p.Dispose()
}
function StrokeRP([double]$x, [double]$y, [double]$w, [double]$h, [double]$r, $pen) {
    $p = RRPath $x $y $w $h $r
    $G.DrawPath($pen, $p)
    $p.Dispose()
}
function FillCircle([double]$cx, [double]$cy, [double]$r, $brush) {
    $G.FillEllipse($brush, [single]($cx - $r), [single]($cy - $r), [single](2 * $r), [single](2 * $r))
}
function StrokeCircle([double]$cx, [double]$cy, [double]$r, $pen) {
    $G.DrawEllipse($pen, [single]($cx - $r), [single]($cy - $r), [single](2 * $r), [single](2 * $r))
}
function FillPts($pts, $brush) {
    $G.FillPolygon($brush, [System.Drawing.PointF[]]$pts)
}
function StrokePts($pts, $pen) {
    $G.DrawPolygon($pen, [System.Drawing.PointF[]]$pts)
}
function Lin([double]$x1, [double]$y1, [double]$x2, [double]$y2, [System.Drawing.Color]$c1, [System.Drawing.Color]$c2) {
    return [System.Drawing.Drawing2D.LinearGradientBrush]::new((Pt $x1 $y1), (Pt $x2 $y2), $c1, $c2)
}
function Rad([double]$cx, [double]$cy, [double]$r, [System.Drawing.Color]$cIn, [System.Drawing.Color]$cOut) {
    $p = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $p.AddEllipse([single]($cx - $r), [single]($cy - $r), [single](2 * $r), [single](2 * $r))
    $pg = [System.Drawing.Drawing2D.PathGradientBrush]::new($p)
    $pg.CenterColor = $cIn
    $sc = [System.Drawing.Color[]]::new($p.PointCount)
    for ($i = 0; $i -lt $p.PointCount; $i++) { $sc[$i] = $cOut }
    $pg.SurroundColors = $sc
    $pg.CenterPoint = Pt $cx $cy
    return $pg
}
function SoftBlob([double]$cx, [double]$cy, [double]$r, [System.Drawing.Color]$c) {
    $p = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $p.AddEllipse([single]($cx - $r), [single]($cy - $r), [single](2 * $r), [single](2 * $r))
    $pg = [System.Drawing.Drawing2D.PathGradientBrush]::new($p)
    $pg.CenterColor = $c
    $edge = [System.Drawing.Color]::FromArgb(0, $c.R, $c.G, $c.B)
    $sc = [System.Drawing.Color[]]::new($p.PointCount)
    for ($i = 0; $i -lt $p.PointCount; $i++) { $sc[$i] = $edge }
    $pg.SurroundColors = $sc
    $pg.CenterPoint = Pt $cx $cy
    $G.FillPath($pg, $p)
    $pg.Dispose()
}
function PenS([System.Drawing.Color]$c, [double]$w) {
    $p = [System.Drawing.Pen]::new($c, [single]$w)
    $p.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $p.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $p.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    return $p
}
function Solid([System.Drawing.Color]$c) {
    return [System.Drawing.SolidBrush]::new($c)
}
function OctPts([double]$cx, [double]$cy, [double]$r) {
    $pts = New-Object System.Collections.ArrayList
    for ($k = 0; $k -lt 8; $k++) {
        $a = (22.5 + 45.0 * $k) * [Math]::PI / 180.0
        [void]$pts.Add((Pt ($cx + [Math]::Cos($a) * $r) ($cy + [Math]::Sin($a) * $r)))
    }
    return $pts.ToArray()
}

# Turret canvas: 512x512 = 32 world px (16 tex px per world px), pivot (256,256), local +X = muzzle (right)
Begin-Tex 512 512

# ---- two parallel accelerator coil rails (y = 256 +- 36) ----
foreach ($cy in @(220, 292)) {
    $b = Solid (C 24 28 44)
    FillRP 296 ($cy - 19) 172 38 14 $b
    $b.Dispose()
    $p = PenS (C 8 10 18) 6
    StrokeRP 296 ($cy - 19) 172 38 14 $p
    $p.Dispose()

    $bg = Lin 0 ($cy - 12) 0 ($cy + 12) (C 120 130 160) (C 46 54 82)
    FillRP 300 ($cy - 12) 164 24 9 $bg
    $bg.Dispose()
    $p = PenS (C 92 100 136 160) 3
    StrokeRP 300 ($cy - 12) 164 24 9 $p
    $p.Dispose()

    $p = PenS (C 255 168 80 160) 4
    $G.DrawLine($p, [single]316, [single]$cy, [single]452, [single]$cy)
    $p.Dispose()

    foreach ($bx in @(334, 370, 406, 442)) {
        SoftBlob $bx $cy 30 (C 255 170 70 120)
        $bg = Lin 0 ($cy - 21) 0 ($cy + 21) (C 255 200 116) (C 200 100 36)
        FillRP ($bx - 11) ($cy - 21) 22 42 8 $bg
        $bg.Dispose()
        $p = PenS (C 88 42 8 240) 4
        StrokeRP ($bx - 11) ($cy - 21) 22 42 8 $p
        $p.Dispose()
        $bg = Lin $bx ($cy - 15) $bx ($cy + 15) (C 255 248 214) (C 255 206 140)
        FillRP ($bx - 4) ($cy - 15) 8 30 4 $bg
        $bg.Dispose()
    }

    SoftBlob 470 $cy 26 (C 255 190 96 130)
    $b = Solid (C 255 216 152)
    FillRP 460 ($cy - 10) 15 20 7 $b
    $b.Dispose()
    $p = PenS (C 110 54 12) 4
    StrokeRP 460 ($cy - 10) 15 20 7 $p
    $p.Dispose()
}

# ---- hub housing: octagon ----
$b = Solid (C 6 8 14 220)
FillPts (OctPts 256 256 66) $b
$b.Dispose()

$b = Lin 190 190 322 322 (C 100 112 144) (C 34 40 62)
FillPts (OctPts 256 256 60) $b
$b.Dispose()
$p = PenS (C 10 12 20) 7
StrokePts (OctPts 256 256 61) $p
$p.Dispose()
$p = PenS (C 160 172 206 110) 3
StrokePts (OctPts 256 256 55) $p
$p.Dispose()

$p = PenS (C 92 44 10 230) 11
StrokePts (OctPts 256 256 44) $p
$p.Dispose()
$p = PenS (C 255 166 76) 7
StrokePts (OctPts 256 256 44) $p
$p.Dispose()

$b = Lin 190 256 322 256 (C 60 68 96) (C 26 30 48)
FillPts (OctPts 256 256 36) $b
$b.Dispose()
$p = PenS (C 12 14 24) 4
StrokePts (OctPts 256 256 37) $p
$p.Dispose()

SoftBlob 256 256 32 (C 255 170 80 150)
$bg = Rad 256 256 15 (C 255 250 228) (C 255 160 70)
FillCircle 256 256 15 $bg
$bg.Dispose()
$p = PenS (C 120 60 14) 4
StrokeCircle 256 256 15 $p
$p.Dispose()
$b = Solid (C 255 255 255 200)
FillCircle 250 250 4.5 $b
$b.Dispose()

Save-Tex 'armor_pierce_turret.png'
Write-Host 'TURRET DONE'
