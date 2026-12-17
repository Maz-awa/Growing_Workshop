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
function P([double]$cx, [double]$cy, [double]$angDeg, [double]$r) {
    $a = $angDeg * [Math]::PI / 180.0
    return Pt ($cx + [Math]::Cos($a) * $r) ($cy + [Math]::Sin($a) * $r)
}
function Begin-Tex([int]$w, [int]$h) {
    $script:BMP = [System.Drawing.Bitmap]::new($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $script:G = [System.Drawing.Graphics]::FromImage($script:BMP)
    $G.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $G.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $G.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
    $G.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAlias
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
function LinPP([System.Drawing.PointF]$p1, [System.Drawing.PointF]$p2, [System.Drawing.Color]$c1, [System.Drawing.Color]$c2) {
    return [System.Drawing.Drawing2D.LinearGradientBrush]::new($p1, $p2, $c1, $c2)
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
function Draw-Text([string]$text, [double]$cx, [double]$cy, [double]$px, [System.Drawing.Color]$fill, [System.Drawing.Color]$shadow, [double]$shadowOff = 3) {
    $font = [System.Drawing.Font]::new('Microsoft YaHei', [single]$px, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $sf = [System.Drawing.StringFormat]::new()
    $sf.Alignment = [System.Drawing.StringAlignment]::Center
    $sf.LineAlignment = [System.Drawing.StringAlignment]::Center
    $sb = Solid $shadow
    $G.DrawString($text, $font, $sb, [single]($cx + $shadowOff), [single]($cy + $shadowOff), $sf)
    $sb.Dispose()
    $sb2 = Solid $fill
    $G.DrawString($text, $font, $sb2, [single]$cx, [single]$cy, $sf)
    $sb2.Dispose()
    $font.Dispose()
    $sf.Dispose()
}

function Draw-Plate([double]$w, [double]$h) {
    $bg = Lin 40 40 ($w - 40) ($h - 40) (C 92 106 140) (C 41 49 70)
    FillRP 12 12 ($w - 24) ($h - 24) 70 $bg
    $bg.Dispose()
    $penO = PenS (C 16 20 30) 20
    StrokeRP 12 12 ($w - 24) ($h - 24) 70 $penO
    $penO.Dispose()
    $penH = PenS (C 165 184 220 80) 5
    StrokeRP 38 38 ($w - 76) ($h - 76) 54 $penH
    $penH.Dispose()
}
function Draw-Rivet([double]$x, [double]$y) {
    $b = Solid (C 22 27 40)
    FillCircle $x $y 20 $b
    $b.Dispose()
    $pn = PenS (C 62 74 104) 4
    StrokeCircle $x $y 17 $pn
    $pn.Dispose()
    $b2 = Solid (C 130 146 180 150)
    FillCircle ($x - 7) ($y - 7) 5 $b2
    $b2.Dispose()
}
function Draw-Well([double]$cx, [double]$cy, [double]$r) {
    $b = Rad $cx $cy $r (C 5 8 14) (C 27 35 56)
    FillCircle $cx $cy $r $b
    $b.Dispose()
    $b2 = Rad $cx $cy ($r * 0.72) (C 3 4 9) (C 14 19 32)
    FillCircle $cx $cy ($r * 0.72) $b2
    $b2.Dispose()
}
function Draw-Ring([double]$cx, [double]$cy, [double]$r, [double]$w, [System.Drawing.Color]$c) {
    $pen = PenS (C 8 10 16 210) ($w + 6)
    StrokeCircle $cx $cy $r $pen
    $pen.Dispose()
    $pen2 = PenS $c $w
    StrokeCircle $cx $cy $r $pen2
    $pen2.Dispose()
    $pen3 = PenS (C 255 255 255 70) ($w * 0.28)
    $G.DrawArc($pen3, [single]($cx - $r), [single]($cy - $r), [single](2 * $r), [single](2 * $r), [single]200, [single]70)
    $pen3.Dispose()
}
function Draw-Rivets1 {
    foreach ($r in @(@(84, 84), @(428, 84), @(84, 428), @(428, 428))) { Draw-Rivet $r[0] $r[1] }
}
function Star4([double]$cx, [double]$cy, [double]$rOut, [double]$rIn, [double]$ang) {
    $pts = @()
    for ($i = 0; $i -lt 8; $i++) {
        $a = $ang + $i * 45
        if ($i % 2 -eq 0) { $rr = $rOut } else { $rr = $rIn }
        $pts += (P $cx $cy $a $rr)
    }
    $b = Solid (C 235 250 255 235)
    FillPts $pts $b
    $b.Dispose()
}
function ShieldPts([double]$cx, [double]$cy, [double]$s) {
    $base = @(@(-106, -110), @(106, -110), @(106, 0), @(72, 84), @(0, 146), @(-72, 84), @(-106, 0))
    $pts = @()
    foreach ($pp in $base) { $pts += (Pt ($cx + $pp[0] * $s) ($cy + $pp[1] * $s)) }
    return $pts
}
function Draw-GlowBase([System.Drawing.Color]$acc) {
    SoftBlob 256 256 205 (C $acc.R $acc.G $acc.B 55)
    SoftBlob 256 256 168 (C $acc.R $acc.G $acc.B 105)
    SoftBlob 256 256 124 (C $acc.R $acc.G $acc.B 175)
    $lr = [Math]::Min(255, [int]($acc.R + 90))
    $lg = [Math]::Min(255, [int]($acc.G + 70))
    $lb = [Math]::Min(255, [int]($acc.B + 40))
    SoftBlob 256 256 88 (C $lr $lg $lb 225)
    SoftBlob 256 256 56 (C 236 246 255 248)
    SoftBlob 256 256 28 (C 255 255 255 255)
    $pn = PenS (C $lr $lg $lb 180) 5
    StrokeCircle 256 256 98 $pn
    $pn.Dispose()
    $pn2 = PenS (C $lr $lg $lb 90) 3
    StrokeCircle 256 256 122 $pn2
    $pn2.Dispose()
    SoftBlob 222 208 34 (C 255 255 255 170)
}

# =========================================================
function Body-Convert {
    Begin-Tex 512 512
    Draw-Plate 512 512
    Draw-Rivets1
    Draw-Well 256 256 140
    Draw-Ring 256 256 160 28 (C 244 205 110)
    $pen = PenS (C 172 132 52) 6
    for ($k = 0; $k -lt 32; $k++) {
        $a = $k * 11.25
        $G.DrawLine($pen, (P 256 256 $a 148), (P 256 256 $a 172))
    }
    $pen.Dispose()
    foreach ($ang in @(45, 135, 225, 315)) {
        $tri = @((P 256 256 $ang 196), (P 256 256 ($ang + 9) 232), (P 256 256 ($ang - 9) 232))
        $br = LinPP (P 256 256 $ang 240) (P 256 256 $ang 200) (C 255 232 160) (C 214 160 60)
        FillPts $tri $br
        $br.Dispose()
        $pn = PenS (C 90 68 22) 4
        StrokePts $tri $pn
        $pn.Dispose()
    }
    Save-Tex 'convert_raft.png'
}

function Body-Splitter {
    Begin-Tex 512 512
    Draw-Plate 512 512
    Draw-Rivets1
    Draw-Well 256 256 132
    $teal = C 80 214 198
    Draw-Ring 256 256 140 18 $teal
    $pn = PenS $teal 18
    foreach ($ang in @(45, 135, 225, 315)) {
        $G.DrawLine($pn, (P 256 256 $ang 150), (P 256 256 $ang 214))
    }
    $pn.Dispose()
    foreach ($ang in @(45, 135, 225, 315)) {
        $c = P 256 256 $ang 224
        $b = Solid (C 60 170 158)
        FillCircle $c.X $c.Y 24 $b
        $b.Dispose()
        $pn2 = PenS (C 12 60 56) 5
        StrokeCircle $c.X $c.Y 24 $pn2
        $pn2.Dispose()
        $b2 = Solid (C 220 255 250)
        FillCircle $c.X $c.Y 9 $b2
        $b2.Dispose()
    }
    Save-Tex 'splitter_raft.png'
}

function Body-Split {
    Begin-Tex 512 512
    Draw-Plate 512 512
    Draw-Rivets1
    Draw-Well 256 256 132
    $pn = PenS (C 170 220 255 160) 8
    foreach ($mid in @(30, 150, 270)) {
        $G.DrawArc($pn, [single](256 - 130), [single](256 - 130), [single]260, [single]260, [single]($mid - 26), [single]52)
    }
    $pn.Dispose()
    foreach ($ang in @(90, 210, 330)) {
        $tri = @((P 256 256 $ang 104), (P 256 256 ($ang + 11) 162), (P 256 256 $ang 210), (P 256 256 ($ang - 11) 162))
        $br = LinPP (P 256 256 $ang 210) (P 256 256 $ang 104) (C 226 180 255) (C 140 78 210)
        FillPts $tri $br
        $br.Dispose()
        $pn2 = PenS (C 245 232 255 200) 4
        StrokePts $tri $pn2
        $pn2.Dispose()
    }
    Save-Tex 'split_raft.png'
}

function Body-Gather {
    Begin-Tex 512 512
    Draw-Plate 512 512
    Draw-Rivets1
    Draw-Well 256 256 112
    for ($k = 0; $k -lt 8; $k++) {
        $a = $k * 45
        $quad = @((P 256 256 $a 108), (P 256 256 ($a + 32) 108), (P 256 256 ($a + 50) 198), (P 256 256 ($a + 18) 198))
        if ($k % 2 -eq 0) { $br = LinPP (P 256 256 $a 108) (P 256 256 ($a + 50) 198) (C 150 238 255) (C 56 170 225) }
        else { $br = LinPP (P 256 256 $a 108) (P 256 256 ($a + 50) 198) (C 100 210 250) (C 36 140 200) }
        FillPts $quad $br
        $br.Dispose()
        $pn = PenS (C 10 40 60 190) 3
        StrokePts $quad $pn
        $pn.Dispose()
    }
    foreach ($ang in @(45, 135, 225, 315)) {
        $c = P 256 256 $ang 222
        Star4 $c.X $c.Y 20 6 $ang
    }
    Save-Tex 'gather_raft.png'
}

function Body-Wide {
    Begin-Tex 1024 512
    Draw-Plate 1024 512
    foreach ($r in @(@(84, 84), @(512, 84), @(940, 84), @(84, 428), @(512, 428), @(940, 428))) { Draw-Rivet $r[0] $r[1] }
    Draw-Well 512 256 120
    Draw-Ring 512 256 138 20 (C 108 214 200)
    $l = @((Pt 250 256), (Pt 307 214), (Pt 307 298))
    $r = @((Pt 774 256), (Pt 717 214), (Pt 717 298))
    foreach ($tri in @($l, $r)) {
        $br = Lin 250 256 774 256 (C 190 240 232) (C 76 180 168)
        FillPts $tri $br
        $br.Dispose()
        $pn = PenS (C 12 50 48) 5
        StrokePts $tri $pn
        $pn.Dispose()
    }
    foreach ($ang in @(45, 135, 225, 315)) {
        $c = P 512 256 $ang 208
        $b = Solid (C 120 222 208 210)
        FillCircle $c.X $c.Y 12 $b
        $b.Dispose()
    }
    Save-Tex 'wide_raft.png'
}

function Body-Boost {
    Begin-Tex 512 512
    Draw-Plate 512 512
    Draw-Rivets1
    Draw-Well 256 256 128
    Draw-Ring 256 256 152 16 (C 88 172 255)
    $cols = @((C 235 244 255), (C 165 214 255), (C 108 178 245))
    for ($i = 0; $i -lt 3; $i++) {
        $y0 = 150 + $i * 46
        $pts = @((Pt 151 ($y0 + 74)), (Pt 256 $y0), (Pt 361 ($y0 + 74)))
        $pnO = PenS (C 10 22 40 200) 36
        $G.DrawLines($pnO, [System.Drawing.PointF[]]$pts)
        $pnO.Dispose()
        $pn = PenS $cols[$i] 26
        $G.DrawLines($pn, [System.Drawing.PointF[]]$pts)
        $pn.Dispose()
    }
    foreach ($ang in @(45, 135, 225, 315)) {
        $c = P 256 256 $ang 214
        $b = Solid (C 120 190 255 220)
        FillCircle $c.X $c.Y 12 $b
        $b.Dispose()
    }
    Save-Tex 'simple_boost_raft.png'
}

function Body-SmallShield {
    Begin-Tex 512 512
    Draw-Plate 512 512
    Draw-Rivets1
    Draw-Well 256 256 130
    $pn0 = PenS (C 100 180 255 55) 26
    StrokeCircle 256 256 208 $pn0
    $pn0.Dispose()
    $pts = ShieldPts 256 256 1.0
    $p = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $p.AddClosedCurve([System.Drawing.PointF[]]$pts, [single]0.3)
    $br = Lin 256 146 256 402 (C 178 222 255) (C 58 128 218)
    $G.FillPath($br, $p)
    $br.Dispose()
    $pn = PenS (C 12 20 34) 7
    $G.DrawPath($pn, $p)
    $pn.Dispose()
    $p.Dispose()
    $pts2 = ShieldPts 256 256 0.8
    $p2 = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $p2.AddClosedCurve([System.Drawing.PointF[]]$pts2, [single]0.3)
    $pn2 = PenS (C 255 255 255 110) 4
    $G.DrawPath($pn2, $p2)
    $pn2.Dispose()
    $p2.Dispose()
    Save-Tex 'small_shield_raft.png'
}

function Body-EnergyShield {
    Begin-Tex 512 512
    Draw-Plate 512 512
    Draw-Rivets1
    Draw-Well 256 256 132
    $hex = @()
    for ($k = 0; $k -lt 6; $k++) { $hex += (P 256 256 ($k * 60) 196) }
    $pn0 = PenS (C 150 230 255 60) 40
    StrokePts $hex $pn0
    $pn0.Dispose()
    $pn = PenS (C 190 244 255) 15
    StrokePts $hex $pn
    $pn.Dispose()
    $hex2 = @()
    for ($k = 0; $k -lt 6; $k++) { $hex2 += (P 256 256 ($k * 60) 150) }
    $pn2 = PenS (C 130 216 255 150) 7
    StrokePts $hex2 $pn2
    $pn2.Dispose()
    foreach ($v in $hex) {
        $b = Solid (C 214 250 255)
        FillCircle $v.X $v.Y 17 $b
        $b.Dispose()
        $pn3 = PenS (C 12 40 60) 4
        StrokeCircle $v.X $v.Y 17 $pn3
        $pn3.Dispose()
    }
    Save-Tex 'energy_shield_raft.png'
}

function Body-SmallThruster {
    Begin-Tex 512 512
    Draw-Plate 512 512
    Draw-Rivets1
    Draw-Well 256 228 106
    # exhaust duct: neck tucked under the ring, flaring into a bell mouth at the bottom (nozzle) edge
    $duct = @((Pt 220 350), (Pt 292 350), (Pt 360 512), (Pt 152 512))
    $b = Lin 256 350 256 512 (C 104 90 164) (C 38 34 66)
    FillPts $duct $b
    $b.Dispose()
    $pn = PenS (C 9 11 18) 7
    StrokePts $duct $pn
    $pn.Dispose()
    $throat = @((Pt 238 368), (Pt 274 368), (Pt 334 512), (Pt 178 512))
    $b = Lin 256 368 256 512 (C 10 12 22) (C 3 4 9)
    FillPts $throat $b
    $b.Dispose()
    $pn = PenS (C 152 130 226 170) 4
    StrokePts $throat $pn
    $pn.Dispose()
    SoftBlob 256 488 48 (C 152 114 242 120)
    Draw-Ring 256 228 122 18 (C 190 142 255)
    $pn = PenS (C 132 94 196) 9
    for ($k = 0; $k -lt 12; $k++) {
        if ($k -eq 3) { continue }
        $a = $k * 30
        $G.DrawLine($pn, (P 256 228 $a 138), (P 256 228 $a 166))
    }
    $pn.Dispose()
    foreach ($ang in @(45, 135, 225, 315)) {
        $c = P 256 228 $ang 196
        $b = Solid (C 200 160 255 220)
        FillCircle $c.X $c.Y 12 $b
        $b.Dispose()
    }
    Save-Tex 'small_thruster_raft.png'
}
function Body-LargeThruster {
    Begin-Tex 1024 1024
    Draw-Plate 1024 1024
    foreach ($r in @(@(84, 84), @(300, 84), @(724, 84), @(940, 84), @(84, 940), @(300, 940), @(724, 940), @(940, 940))) { Draw-Rivet $r[0] $r[1] }
    Draw-Well 512 512 250
    for ($k = 0; $k -lt 16; $k++) {
        $a = $k * 22.5
        $quad = @((P 512 512 $a 185), (P 512 512 ($a + 9) 185), (P 512 512 ($a + 14) 256), (P 512 512 ($a + 5) 256))
        if ($k % 2 -eq 0) { $br = LinPP (P 512 512 $a 185) (P 512 512 ($a + 14) 256) (C 196 160 255 235) (C 118 86 196 235) }
        else { $br = LinPP (P 512 512 $a 185) (P 512 512 ($a + 14) 256) (C 140 106 220 235) (C 72 52 130 235) }
        FillPts $quad $br
        $br.Dispose()
    }
    $pn = PenS (C 172 130 250 190) 10
    StrokeCircle 512 512 178 $pn
    $pn.Dispose()
    $b = Solid (C 14 16 26)
    FillRP 330 108 364 96 24 $b
    $b.Dispose()
    $pn2 = PenS (C 96 74 150) 8
    for ($x = 362; $x -le 662; $x += 40) { $G.DrawLine($pn2, (Pt $x 128), (Pt $x 184)) }
    $pn2.Dispose()
    foreach ($gx in @(118, 786)) {
        $b = Solid (C 14 16 26)
        FillRP $gx 380 120 264 26 $b
        $b.Dispose()
        $pn3 = PenS (C 96 74 150) 8
        for ($x = $gx + 22; $x -le $gx + 100; $x += 26) { $G.DrawLine($pn3, (Pt $x 404), (Pt $x 620)) }
        $pn3.Dispose()
    }
    # engine deck: dark recessed panel at the nozzle side
    $b = Lin 512 790 512 1024 (C 16 19 32) (C 7 9 16)
    FillRP 150 790 724 234 40 $b
    $b.Dispose()
    $pn = PenS (C 88 90 146 200) 6
    StrokeRP 150 790 724 234 40 $pn
    $pn.Dispose()
    # three exhaust ducts: necks emerge from under the ring, mouths cut through the bottom edge
    foreach ($mx in @(256, 512, 768)) {
        $dx = $mx - 512.0
        $len = [Math]::Sqrt($dx * $dx + 512.0 * 512.0)
        $ux = $dx / $len
        $uy = 512.0 / $len
        $px = -$uy
        $py = $ux
        $ncx = 512.0 + $ux * 273.0
        $ncy = 512.0 + $uy * 273.0
        $e1 = Pt ($ncx + $px * 56) ($ncy + $py * 56)
        $e2 = Pt ($ncx - $px * 56) ($ncy - $py * 56)
        if ($e1.X -gt $e2.X) { $tmp = $e2; $e2 = $e1; $e1 = $tmp }
        $outer = @($e1, $e2, (Pt ($mx + 85) 1024), (Pt ($mx - 85) 1024))
        $b = Lin 0 760 0 1024 (C 104 90 164) (C 36 32 62)
        FillPts $outer $b
        $b.Dispose()
        $pn = PenS (C 9 11 18) 8
        StrokePts $outer $pn
        $pn.Dispose()
        $t1 = Pt ($ncx + $px * 32) ($ncy + $py * 32)
        $t2 = Pt ($ncx - $px * 32) ($ncy - $py * 32)
        if ($t1.X -gt $t2.X) { $tmp = $t2; $t2 = $t1; $t1 = $tmp }
        $throat = @($t1, $t2, (Pt ($mx + 62) 1024), (Pt ($mx - 62) 1024))
        $b = Lin 0 760 0 1024 (C 10 12 22) (C 3 4 9)
        FillPts $throat $b
        $b.Dispose()
        $pn = PenS (C 152 130 226 170) 4
        StrokePts $throat $pn
        $pn.Dispose()
        SoftBlob $mx 990 50 (C 152 114 242 110)
    }
    Draw-Ring 512 512 272 26 (C 172 126 250)
    Save-Tex 'large_thruster_raft.png'
}
function Body-ArmorPierce {
    Begin-Tex 512 512
    Draw-Plate 512 512
    Draw-Rivets1
    Draw-Well 256 256 112
    $amber = C 255 160 70
    # four diagonal coil rods
    $pn = PenS $amber 14
    foreach ($ang in @(45, 135, 225, 315)) {
        $G.DrawLine($pn, (P 256 256 $ang 158), (P 256 256 $ang 190))
    }
    $pn.Dispose()
    Draw-Ring 256 256 150 22 $amber
    $pn = PenS (C 255 206 130 175) 6
    StrokeCircle 256 256 122 $pn
    $pn.Dispose()
    # coil nodes at the diagonal ends
    foreach ($ang in @(45, 135, 225, 315)) {
        $c = P 256 256 $ang 196
        $b = Solid (C 24 26 40)
        FillCircle $c.X $c.Y 25 $b
        $b.Dispose()
        $pn = PenS (C 255 170 80 230) 6
        StrokeCircle $c.X $c.Y 19 $pn
        $pn.Dispose()
        $b = Solid (C 255 232 180)
        FillCircle $c.X $c.Y 8 $b
        $b.Dispose()
    }
    # circuit traces + vias (skip the 4 cardinal directions: they sit under the port arrows)
    $pn = PenS (C 255 182 96 170) 4
    foreach ($ang in @(30, 60, 120, 150, 210, 240, 300, 330)) {
        $G.DrawLine($pn, (P 256 256 $ang 168), (P 256 256 $ang 186))
    }
    $pn.Dispose()
    foreach ($ang in @(30, 60, 120, 150, 210, 240, 300, 330)) {
        $c = P 256 256 $ang 192
        $b = Solid (C 255 214 140)
        FillCircle $c.X $c.Y 7 $b
        $b.Dispose()
    }
    # concentric coil arcs around each diagonal node
    $penArc = PenS (C 255 184 100 130) 8
    foreach ($ang in @(45, 135, 225, 315)) {
        $G.DrawArc($penArc, [single](40), [single](40), [single](432), [single](432), [single]($ang - 14), [single]28)
    }
    $penArc.Dispose()
    $penArc = PenS (C 255 210 150 80) 4
    foreach ($ang in @(45, 135, 225, 315)) {
        $G.DrawArc($penArc, [single](24), [single](24), [single](464), [single](464), [single]($ang - 10), [single]20)
    }
    $penArc.Dispose()
    Save-Tex 'armor_pierce_raft.png'
}
function Glow-ArmorPierce {
    Begin-Tex 512 512
    Draw-GlowBase (C 255 160 70)
    $bolt = @((Pt 310 86), (Pt 180 268), (Pt 250 268), (Pt 210 426), (Pt 348 240), (Pt 274 240))
    $pn = PenS (C 90 44 8 230) 12
    StrokePts $bolt $pn
    $pn.Dispose()
    $b = Solid (C 255 246 214)
    FillPts $bolt $b
    $b.Dispose()
    Save-Tex 'armor_pierce_raft_glow.png'
}
# ================= glows =================
function Glow-Convert {
    Begin-Tex 512 512
    Draw-GlowBase (C 240 196 96)
    Draw-Text '¥' 256 256 190 (C 255 252 240) (C 60 36 8 220) 5
    Save-Tex 'convert_raft_glow.png'
}
function Glow-Splitter {
    Begin-Tex 512 512
    Draw-GlowBase (C 70 205 190)
    Save-Tex 'splitter_raft_glow.png'
}
function Glow-Split {
    Begin-Tex 512 512
    Draw-GlowBase (C 198 140 255)
    Save-Tex 'split_raft_glow.png'
}
function Glow-Gather {
    Begin-Tex 512 512
    Draw-GlowBase (C 80 214 250)
    Save-Tex 'gather_raft_glow.png'
}
function Glow-Wide {
    Begin-Tex 512 512
    Draw-GlowBase (C 100 214 200)
    Save-Tex 'wide_raft_glow.png'
}
function Glow-Boost {
    Begin-Tex 512 512
    Draw-GlowBase (C 80 166 250)
    $arr = @((Pt 256 150), (Pt 336 240), (Pt 288 240), (Pt 288 356), (Pt 224 356), (Pt 224 240), (Pt 176 240))
    $pn = PenS (C 14 40 80 220) 10
    StrokePts $arr $pn
    $pn.Dispose()
    $b = Solid (C 240 250 255)
    FillPts $arr $b
    $b.Dispose()
    Save-Tex 'simple_boost_raft_glow.png'
}
function Glow-SmallShield {
    Begin-Tex 512 512
    Draw-GlowBase (C 120 196 255)
    Save-Tex 'small_shield_raft_glow.png'
}
function Glow-EnergyShield {
    Begin-Tex 512 512
    Draw-GlowBase (C 150 232 255)
    Save-Tex 'energy_shield_raft_glow.png'
}
function Glow-SmallThruster {
    Begin-Tex 512 512
    Draw-GlowBase (C 186 140 255)
    Save-Tex 'small_thruster_raft_glow.png'
}
function Glow-LargeThruster {
    Begin-Tex 512 512
    Draw-GlowBase (C 150 104 250)
    Save-Tex 'large_thruster_raft_glow.png'
}

Body-Convert
Body-Splitter
Body-Split
Body-Gather
Body-Wide
Body-Boost
Body-SmallShield
Body-EnergyShield
Body-SmallThruster
Body-LargeThruster
Body-ArmorPierce
Glow-Convert
Glow-Splitter
Glow-Split
Glow-Gather
Glow-Wide
Glow-Boost
Glow-SmallShield
Glow-EnergyShield
Glow-SmallThruster
Glow-LargeThruster
Glow-ArmorPierce
Write-Host 'ALL DONE'
