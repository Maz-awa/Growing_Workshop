Add-Type -AssemblyName System.Drawing

function C([int]$r, [int]$g, [int]$b, [int]$a = 255) {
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
function Save-Tex($tex, [string]$name) {
    $tex.g.Dispose()
    $tex.bmp.Save("D:\Godot_Relay-snowfox_creation\godot_relay\_Project\Arts\rafts\$name", [System.Drawing.Imaging.ImageFormat]::Png)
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
function Lin($g, [single]$x1, [single]$y1, [single]$x2, [single]$y2, [System.Drawing.Color]$c1, [System.Drawing.Color]$c2) {
    $rect = New-Object System.Drawing.RectangleF $x1, $y1, ($x2 - $x1), ($y2 - $y1)
    if ($rect.Width -eq 0) { $rect.Width = 0.01 }
    if ($rect.Height -eq 0) { $rect.Height = 0.01 }
    return New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, $c1, $c2, ([System.Drawing.Drawing2D.LinearGradientMode]::Vertical)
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

# ---------- Body ----------
$t = Begin-Tex 512 512
$g = $t.g
Draw-Plate $g
foreach ($p in @(@(84,84), @(428,84), @(84,428), @(428,428))) { Draw-Rivet $g $p[0] $p[1] }

# directional shield arc on the UP side
$darkPen = PenS (C 8 12 24) 30
$g.DrawArc($darkPen, 56, 56, 400, 400, 236, 68)
$darkPen.Dispose()
$arcCol = PenS (C 130 215 255) 14
$g.DrawArc($arcCol, 56, 56, 400, 400, 236, 68)
$arcCol.Dispose()
$arcHi = PenS (C 220 242 255 200) 4
$g.DrawArc($arcHi, 56, 56, 400, 400, 240, 60)
$arcHi.Dispose()
# arc end caps
foreach ($a in @(236, 304)) {
    $pt = P 256 256 $a 200
    $cap = Solid (C 190 230 255)
    FillCircle $g $pt.X $pt.Y 11 $cap
    $cap.Dispose()
}

# central emitter well
$well = Solid (C 8 11 22)
FillCircle $g 256 256 112 $well
$well.Dispose()
$ringDark = PenS (C 12 18 34) 34
StrokeCircle $g 256 256 132 $ringDark
$ringDark.Dispose()
$ring = PenS (C 120 205 255) 22
StrokeCircle $g 256 256 132 $ring
$ring.Dispose()
$innerWell = Solid (C 16 22 40)
FillCircle $g 256 256 92 $innerWell
$innerWell.Dispose()
$thin = PenS (C 170 225 255 150) 5
StrokeCircle $g 256 256 92 $thin
$thin.Dispose()
# emitter cross lines (direction indicator)
foreach ($rot in @(0, 90)) {
    $sx = 256 + [math]::Cos($rot * [math]::PI / 180.0) * 70
    $sy = 256 + [math]::Sin($rot * [math]::PI / 180.0) * 70
    $ex = 256 + [math]::Cos($rot * [math]::PI / 180.0) * 110
    $ey = 256 + [math]::Sin($rot * [math]::PI / 180.0) * 110
    $p1 = PenS (C 110 190 240 150) 6
    $g.DrawLine($p1, $sx, $sy, $ex, $ey)
    $p1.Dispose()
}
# core
SoftBlob $g 256 256 60 (C 120 210 255 170)
$corePen = PenS (C 245 252 255) 0.1
$core = Solid (C 235 250 255)
FillCircle $g 256 256 26 $core
$core.Dispose()
$coreOut = PenS (C 60 140 210) 5
StrokeCircle $g 256 256 26 $coreOut
$coreOut.Dispose()
Save-Tex $t 'energy_wall_raft.png'

# ---------- Glow ----------
$t = Begin-Tex 512 512
$g = $t.g
SoftBlob $g 256 256 150 (C 110 200 255 150)
$arcGlow = PenS (C 150 225 255 220) 16
$g.DrawArc($arcGlow, 56, 56, 400, 400, 236, 68)
$arcGlow.Dispose()
$arcCore = PenS (C 235 250 255 230) 5
$g.DrawArc($arcCore, 56, 56, 400, 400, 236, 68)
$arcCore.Dispose()
SoftBlob $g 256 256 44 (C 230 248 255 230)
$dot = Solid (C 255 255 255)
FillCircle $g 256 256 14 $dot
$dot.Dispose()
Save-Tex $t 'energy_wall_raft_glow.png'
Write-Host 'ENERGY WALL ART DONE'
