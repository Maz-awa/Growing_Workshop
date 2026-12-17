Add-Type -AssemblyName System.Drawing

$RAFTS = 'D:\Godot_Relay-snowfox_creation\godot_relay\_Project\Arts\rafts'
$ENEMIES = 'D:\Godot_Relay-snowfox_creation\godot_relay\_Project\Arts\enemies'

function C([int]$r, [int]$g, [int]$b, [int]$a = 255) {
    return [System.Drawing.Color]::FromArgb($a, $r, $g, $b)
}
function Col([int]$r, [int]$g, [int]$b, [int]$a = 255) {
    return [System.Drawing.Color]::FromArgb($a, $r, $g, $b)
}
function Pt([single]$x, [single]$y) { return New-Object System.Drawing.PointF $x, $y }
function P([single]$cx, [single]$cy, [single]$ang, [single]$r) {
    return Pt ($cx + [math]::Cos($ang * [math]::PI / 180.0) * $r) ($cy + [math]::Sin($ang * [math]::PI / 180.0) * $r)
}
function Solid([System.Drawing.Color]$c) { return New-Object System.Drawing.SolidBrush $c }
function PenS([System.Drawing.Color]$c, [single]$w) {
    $p = New-Object System.Drawing.Pen $c, $w
    $p.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $p.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $p.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    return $p
}
function Begin-Tex([int]$w, [int]$h) {
    $bmp = New-Object System.Drawing.Bitmap $w, $h, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.Clear([System.Drawing.Color]::Transparent)
    return @{ bmp = $bmp; g = $g }
}
function Save-Tex($tex, [string]$dir, [string]$name) {
    $tex.g.Dispose()
    $tex.bmp.Save((Join-Path $dir $name), [System.Drawing.Imaging.ImageFormat]::Png)
    $tex.bmp.Dispose()
    Write-Host "saved $name"
}
function RRPath([single]$x, [single]$y, [single]$w, [single]$h, [single]$r) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = $r * 2
    $path.AddArc($x, $y, $d, $d, 180, 90)
    $path.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $path.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $path.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $path.CloseFigure()
    return $path
}
function FillRP($g, [single]$x, [single]$y, [single]$w, [single]$h, [single]$r, $brush) {
    $path = RRPath $x $y $w $h $r
    $g.FillPath($brush, $path)
    $path.Dispose()
}
function StrokeRP($g, [single]$x, [single]$y, [single]$w, [single]$h, [single]$r, $pen) {
    $path = RRPath $x $y $w $h $r
    $g.DrawPath($pen, $path)
    $path.Dispose()
}
function Lin($g, [single]$x1, [single]$y1, [single]$x2, [single]$y2, [System.Drawing.Color]$c1, [System.Drawing.Color]$c2, [bool]$horizontal = $false) {
    $rect = New-Object System.Drawing.RectangleF $x1, $y1, ($x2 - $x1), ($y2 - $y1)
    if ($rect.Width -eq 0) { $rect.Width = 0.01 }
    if ($rect.Height -eq 0) { $rect.Height = 0.01 }
    $mode = [System.Drawing.Drawing2D.LinearGradientMode]::Vertical
    if ($horizontal) { $mode = [System.Drawing.Drawing2D.LinearGradientMode]::Horizontal }
    return New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, $c1, $c2, $mode
}
function SoftBlob($g, [single]$x, [single]$y, [single]$r, [System.Drawing.Color]$c) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddEllipse(($x - $r), ($y - $r), ($r * 2), ($r * 2))
    $pgb = New-Object System.Drawing.Drawing2D.PathGradientBrush $path
    $pgb.CenterColor = $c
    $pgb.SurroundColors = @([System.Drawing.Color]::FromArgb(0, $c.R, $c.G, $c.B))
    $g.FillPath($pgb, $path)
    $pgb.Dispose(); $path.Dispose()
}
function FillCircle($g, [single]$cx, [single]$cy, [single]$r, $brush) {
    $g.FillEllipse($brush, ($cx - $r), ($cy - $r), ($r * 2), ($r * 2))
}
function StrokeCircle($g, [single]$cx, [single]$cy, [single]$r, $pen) {
    $g.DrawEllipse($pen, ($cx - $r), ($cy - $r), ($r * 2), ($r * 2))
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
    $pn = PenS $color $lw; $g.DrawPolygon($pn, $pts.ToArray()); $pn.Dispose()
}
function Draw-Plate($g) {
    $b1 = Lin $g 0 12 0 500 (C 58 66 98) (C 28 33 52)
    FillRP $g 12 12 488 488 70 $b1
    $b1.Dispose()
    $pen = PenS (C 8 10 18) 20
    StrokeRP $g 12 12 488 488 70 $pen
    $pen.Dispose()
    $pen2 = PenS (C 150 162 200 65) 3
    StrokeRP $g 40 40 432 432 50 $pen2
    $pen2.Dispose()
}
function Draw-Rivet($g, [single]$x, [single]$y) {
    $b = Solid (C 16 19 30)
    FillCircle $g $x $y 20 $b
    $b.Dispose()
    $pen = PenS (C 70 80 110) 4
    StrokeCircle $g $x $y 20 $pen
    $pen.Dispose()
    $dot = Solid (C 150 190 230 160)
    FillCircle $g ($x - 6) ($y - 6) 4 $dot
    $dot.Dispose()
}

# ================= Laser raft body =================
$t = Begin-Tex 512 512
$g = $t.g
Draw-Plate $g
foreach ($p in @(@(84,84), @(428,84), @(84,428), @(428,428))) { Draw-Rivet $g $p[0] $p[1] }

# violet focus ring
$well = Solid (C 8 10 22)
FillCircle $g 256 256 108 $well
$well.Dispose()
$ringDark = PenS (C 14 12 30) 30
StrokeCircle $g 256 256 128 $ringDark
$ringDark.Dispose()
$ring = PenS (C 196 120 255) 20
StrokeCircle $g 256 256 128 $ring
$ring.Dispose()
$ringHi = PenS (C 242 214 255 210) 4
$g.DrawArc($ringHi, 128, 128, 256, 256, 190, 70)
$ringHi.Dispose()
$inner = PenS (C 255 180 255 110) 4
StrokeCircle $g 256 256 94 $inner
$inner.Dispose()

# four focusing prongs at diagonals
foreach ($ang in @(45, 135, 225, 315)) {
    $p1 = P 256 256 $ang 152
    $p2 = P 256 256 $ang 204
    $q1 = P 256 256 ($ang + 3.5) 152
    $q2 = P 256 256 ($ang + 3.5) 204
    FillPts $g @($p1.X, $p1.Y, $q1.X, $q1.Y, $q2.X, $q2.Y, $p2.X, $p2.Y) (Col 196 120 255 255)
    $c = P 256 256 $ang 210
    $b = Solid (C 250 226 255)
    FillCircle $g $c.X $c.Y 10 $b
    $b.Dispose()
}

# side capacitors (left/right mid edges are covered by port triangles, so put them upper/lower quadrants)
foreach ($side in @(1, -1)) {
    $cx = 256 + $side * 176
    foreach ($cy in @(150, 362)) {
        $b = Lin $g ($cx - 40) ($cy - 16) ($cx + 40) ($cy + 16) (C 40 30 64) (C 22 16 38)
        FillRP $g ($cx - 40) ($cy - 16) 80 32 8 $b
        $b.Dispose()
        $capPen = PenS (C 150 96 210 230) 25
        StrokeRP $g ($cx - 40) ($cy - 16) 80 32 8 $capPen
        $capPen.Dispose()
        for ($k = -1; $k -le 1; $k++) {
            $bar = Solid (C 220 170 255)
            $g.FillRectangle($bar, ($cx + $k * 20 - 4), ($cy - 10), 8, 20)
            $bar.Dispose()
        }
    }
}
# connecting traces from capacitors to ring
foreach ($side in @(1, -1)) {
    $cx = 256 + $side * 176
    foreach ($cy in @(150, 362)) {
        $tx = 256 + ($cx - 256) * 0.55
        $pn = PenS (C 196 140 255 160) 5
        $g.DrawLine($pn, $cx, $cy, $tx, $cy)
        $pn.Dispose()
    }
}
SoftBlob $g 256 256 74 (C 190 110 255 150)
$core = Solid (C 245 232 255)
FillCircle $g 256 256 30 $core
$core.Dispose()
$coreOut = PenS (C 150 80 220) 6
StrokeCircle $g 256 256 30 $coreOut
$coreOut.Dispose()
Save-Tex $t $RAFTS 'laser_raft.png'

# ================= Laser raft glow =================
$t = Begin-Tex 512 512
$g = $t.g
SoftBlob $g 256 256 160 (C 190 110 255 150)
$star1 = PenS (C 240 210 255 230) 10
$g.DrawLine($star1, 256, 120, 256, 392)
$g.DrawLine($star1, 120, 256, 392, 256)
$star1.Dispose()
SoftBlob $g 256 256 48 (C 245 228 255 240)
$dot = Solid (C 255 255 255)
FillCircle $g 256 256 16 $dot
$dot.Dispose()
Save-Tex $t $RAFTS 'laser_raft_glow.png'

# ================= Laser turret =================
$t = Begin-Tex 512 512
$g = $t.g
# hub
$hub = Solid (C 10 12 22)
FillCircle $g 150 256 96 $hub
$hub.Dispose()
$hubRing = PenS (C 14 16 30) 26
StrokeCircle $g 150 256 74 $hubRing
$hubRing.Dispose()
$ringV = PenS (C 196 120 255) 18
StrokeCircle $g 150 256 74 $ringV
$ringV.Dispose()
$ringHi = PenS (C 242 214 255 200) 4
$g.DrawArc($ringHi, 90, 196, 120, 120, 190, 70)
$ringHi.Dispose()
$hubCore = Solid (C 250 228 255)
FillCircle $g 150 256 30 $hubCore
$hubCore.Dispose()
# barrel
$bar = Lin $g 250 214 460 298 (C 92 88 120) (C 40 38 60)
FillRP $g 244 214 216 84 30 $bar
$bar.Dispose()
$barPen = PenS (C 8 10 18) 16
StrokeRP $g 244 214 216 84 30 $barPen
$barPen.Dispose()
$innerBar = Lin $g 270 232 440 280 (C 30 28 46) (C 14 12 24)
FillRP $g 268 232 176 48 18 $innerBar
$innerBar.Dispose()
# two side rails
foreach ($ry in @(206, 306)) {
    $rail = PenS (C 130 110 170) 8
    $g.DrawLine($rail, 262, $ry, 436, $ry)
    $rail.Dispose()
}
# muzzle lens
$lensDark = Solid (C 12 10 22)
FillCircle $g 448 256 42 $lensDark
$lensDark.Dispose()
SoftBlob $g 448 256 40 (C 200 120 255 210)
$lens = Solid (C 245 228 255)
FillCircle $g 448 256 20 $lens
$lens.Dispose()
$lensPen = PenS (C 150 80 220) 6
StrokeCircle $g 448 256 20 $lensPen
$lensPen.Dispose()
# heat vents on top of barrel
for ($k = 0; $k -lt 4; $k++) {
    $vx = 300 + $k * 28
    $v = Solid (C 196 120 255 190)
    $g.FillRectangle($v, $vx, 222, 12, 18)
    $v.Dispose()
}
Save-Tex $t $RAFTS 'laser_turret.png'

# ================= Shield enemy sprite =================
$t = Begin-Tex 512 512
$g = $t.g
SoftBlob $g 256 256 200 (C 130 170 255 90)
# outer octagon
$outer = @(256,52, 400,104, 460,256, 400,408, 256,460, 112,408, 52,256, 112,104)
FillPts $g $outer (Col 46 54 96 255)
StrokePts $g $outer (Col 8 10 18 255) 14
# inner octagon
$inner = @(256,104, 362,144, 410,256, 362,368, 256,408, 150,368, 102,256, 150,144)
FillPts $g $inner (Col 82 98 150 255)
StrokePts $g $inner (Col 22 30 54 255) 6
# shield emitters on left/right
foreach ($x in @(92, 420)) {
    $b = Solid (C 16 20 36)
    FillCircle $g $x 256 34 $b
    $b.Dispose()
    $pn = PenS (C 150 214 255) 8
    StrokeCircle $g $x 256 34 $pn
    $pn.Dispose()
    $dot = Solid (C 220 245 255)
    FillCircle $g $x 256 12 $dot
    $dot.Dispose()
}
# central eye
$eb = Solid (C 8 10 18)
FillCircle $g 256 240 72 $eb
$eb.Dispose()
$er = Solid (C 140 214 255)
FillCircle $g 256 240 58 $er
$er.Dispose()
$ew = Solid (C 250 252 255)
FillCircle $g 256 240 24 $ew
$ew.Dispose()
# armor strip
$strip = Solid (C 120 190 235 200)
$g.FillRectangle($strip, 180, 380, 152, 22)
$strip.Dispose()
Save-Tex $t $ENEMIES 'shield_enemy.png'
Write-Host 'LASER AND SHIELD ART DONE'
