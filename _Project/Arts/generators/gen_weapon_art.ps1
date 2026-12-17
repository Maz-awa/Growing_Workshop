Add-Type -AssemblyName System.Drawing

function C([int]$r, [int]$g, [int]$b, [int]$a = 255) {
  return [System.Drawing.Color]::FromArgb($a, $r, $g, $b)
}
function Pt([single]$x, [single]$y) { return New-Object System.Drawing.PointF $x, $y }
function Solid($c) { return New-Object System.Drawing.SolidBrush $c }
function PenS($c, [single]$w) {
  $p = New-Object System.Drawing.Pen $c, $w
  $p.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
  $p.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
  $p.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
  return $p
}
function RRPath([single]$x, [single]$y, [single]$w, [single]$h, [single]$r) {
  $p = New-Object System.Drawing.Drawing2D.GraphicsPath
  $d = $r * 2
  if ($d -gt $w) { $d = $w }
  if ($d -gt $h) { $d = $h }
  $p.AddArc($x, $y, $d, $d, 180, 90)
  $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
  $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
  $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
  $p.CloseFigure()
  return $p
}
function FillRP($g, [single]$x, [single]$y, [single]$w, [single]$h, [single]$r, $brush) {
  if ($brush -is [System.Drawing.Color]) { $brush = Solid $brush }
  $p = RRPath $x $y $w $h $r
  $g.FillPath($brush, $p)
  $p.Dispose()
}
function StrokeRP($g, [single]$x, [single]$y, [single]$w, [single]$h, [single]$r, $pen) {
  $p = RRPath $x $y $w $h $r
  $g.DrawPath($pen, $p)
  $p.Dispose()
}
function FillCircle($g, [single]$cx, [single]$cy, [single]$rad, $brush) {
  if ($brush -is [System.Drawing.Color]) { $brush = Solid $brush }
  $g.FillEllipse($brush, $cx - $rad, $cy - $rad, $rad * 2, $rad * 2)
}
function StrokeCircle($g, [single]$cx, [single]$cy, [single]$rad, $pen) {
  $g.DrawEllipse($pen, $cx - $rad, $cy - $rad, $rad * 2, $rad * 2)
}
function Lin($g, [single]$x1, [single]$y1, [single]$x2, [single]$y2, $c1, $c2) {
  $b = New-Object System.Drawing.Drawing2D.LinearGradientBrush((Pt $x1 $y1), (Pt $x2 $y2), $c1, $c2)
  return $b
}
function LinV($g, [single]$x, [single]$y, [single]$w, [single]$h, $c1, $c2) {
  $b = New-Object System.Drawing.Drawing2D.LinearGradientBrush((Pt $x $y), (Pt $x ($y + $h)), $c1, $c2)
  return $b
}
function LinH($g, [single]$x, [single]$y, [single]$w, [single]$h, $c1, $c2) {
  $b = New-Object System.Drawing.Drawing2D.LinearGradientBrush((Pt $x $y), (Pt ($x + $w) $y), $c1, $c2)
  return $b
}
function SoftBlob($g, [single]$cx, [single]$cy, [single]$rad, $c) {
  $path = New-Object System.Drawing.Drawing2D.GraphicsPath
  $path.AddEllipse($cx - $rad, $cy - $rad, $rad * 2, $rad * 2)
  $p0 = Pt $cx $cy
  $p1 = Pt ($cx + $rad) $cy
  $b = New-Object System.Drawing.Drawing2D.PathGradientBrush $path
  $b.CenterPoint = $p0
  $b.CenterColor = $c
  $b.SurroundColors = [System.Drawing.Color[]]@((C $c.R $c.G $c.B 0))
  $g.FillPath($b, $path)
  $b.Dispose(); $path.Dispose()
}
function Begin-Tex([int]$w, [int]$h) {
  $script:tex = New-Object System.Drawing.Bitmap $w, $h, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $script:g = [System.Drawing.Graphics]::FromImage($script:tex)
  $script:g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $script:g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
  $script:g.Clear([System.Drawing.Color]::Transparent)
  return $script:g
}
function Save-Tex([string]$name) {
  $dir = 'D:\Godot_Relay-snowfox_creation\godot_relay\_Project\Arts\rafts'
  $script:g.Dispose()
  $script:tex.Save((Join-Path $dir ($name + '.png')), [System.Drawing.Imaging.ImageFormat]::Png)
  $script:tex.Dispose()
  Write-Host "saved $name.png"
}
function Draw-Plate($g) {
  $b = Lin $g 12 12 500 500 (C 78 90 130) (C 32 38 58)
  FillRP $g 12 12 488 488 70 $b; $b.Dispose()
  $p = PenS (C 8 10 18) 12; StrokeRP $g 12 12 488 488 70 $p; $p.Dispose()
  $p = PenS (C 150 164 204 90) 4; StrokeRP $g 38 38 436 436 50 $p; $p.Dispose()
  foreach ($r in @(@(84,84), @(428,84), @(84,428), @(428,428))) {
    FillCircle $g $r[0] $r[1] 20 (C 20 24 36)
    $p = PenS (C 104 114 150) 4; StrokeCircle $g $r[0] $r[1] 20 $p; $p.Dispose()
    FillCircle $g $r[0] $r[1] 9 (C 60 68 96)
  }
}
function Draw-Ring($g, [single]$cx, [single]$cy, [single]$rad, [single]$w, $c) {
  $p = PenS (C 12 14 24) ($w + 8); StrokeCircle $g $cx $cy $rad $p; $p.Dispose()
  $p = PenS $c $w; StrokeCircle $g $cx $cy $rad $p; $p.Dispose()
  $hi = C ([int]($c.R * 0.55 + 255 * 0.45)) ([int]($c.G * 0.55 + 255 * 0.45)) ([int]($c.B * 0.55 + 255 * 0.45)) 190
  $p = PenS $hi ([Math]::Max(2, $w * 0.28))
  $g.DrawArc($p, $cx - $rad, $cy - $rad, $rad * 2, $rad * 2, 196, 92)
  $p.Dispose()
}
function Draw-Well($g, [single]$cx, [single]$cy, [single]$rad) {
  FillCircle $g $cx $cy $rad (C 14 16 26)
  $p = PenS (C 4 5 10) 8; StrokeCircle $g $cx $cy $rad $p; $p.Dispose()
  $inner = New-Object System.Drawing.Drawing2D.GraphicsPath
  $inner.AddEllipse($cx - $rad * 0.78, $cy - $rad * 0.78, $rad * 1.56, $rad * 1.56)
  $b = New-Object System.Drawing.Drawing2D.PathGradientBrush $inner
  $b.CenterPoint = Pt ($cx - $rad * 0.2) ($cy - $rad * 0.25)
  $b.CenterColor = (C 60 68 92)
  $b.SurroundColors = [System.Drawing.Color[]]@((C 10 12 20))
  $g.FillPath($b, $inner)
  $b.Dispose(); $inner.Dispose()
}
function Draw-Bolt($g, [single]$x, [single]$y, $c) {
  FillCircle $g $x $y 26 (C 12 14 22)
  $p = PenS $c 8; StrokeCircle $g $x $y 26 $p; $p.Dispose()
  FillCircle $g $x $y 10 (C 20 24 36)
  $p = PenS (C 210 216 236 200) 5; StrokeCircle $g $x $y 26 $p; $p.Dispose()
  # overwrite ring with color
  $p = PenS $c 8; StrokeCircle $g $x $y 26 $p; $p.Dispose()
}
function Draw-CornerPip($g) {
  foreach ($a in @(45, 135, 225, 315)) {
    $rad = [Math]::PI / 180.0 * $a
    $x = 256 + [Math]::Cos($rad) * 200
    $y = 256 + [Math]::Sin($rad) * 200
    FillCircle $g $x $y 14 (C 12 14 22)
    FillCircle $g $x $y 7 (C 190 200 228)
  }
}

$dir = 'D:\Godot_Relay-snowfox_creation\godot_relay\_Project\Arts\rafts'

# ============================================================
# BODY TEXTURES (512x512, one cell = 512)
# ============================================================

# --- basic (light blue / single-barrel) ---
$g = Begin-Tex 512 512; Draw-Plate $g
Draw-Well $g 256 256 108
Draw-Ring $g 256 256 128 20 (C 140 205 255)
foreach ($a in @(30,150,210,330)) {
  $rad = [Math]::PI / 180.0 * $a
  $x1 = 256 + [Math]::Cos($rad) * 152; $y1 = 256 + [Math]::Sin($rad) * 152
  $x2 = 256 + [Math]::Cos($rad) * 182; $y2 = 256 + [Math]::Sin($rad) * 182
  $p = PenS (C 140 205 255 160) 8; $g.DrawLine($p, $x1, $y1, $x2, $y2); $p.Dispose()
}
$p = PenS (C 140 205 255 120) 4; StrokeCircle $g 256 256 82 $p; $p.Dispose()
Draw-CornerPip $g
Save-Tex 'basic_raft'

$g = Begin-Tex 512 512
SoftBlob $g 256 256 120 (C 140 205 255 120)
FillCircle $g 256 256 58 (C 10 14 24)
$p = PenS (C 140 205 255) 10; StrokeCircle $g 256 256 66 $p; $p.Dispose()
FillCircle $g 256 256 34 (C 28 40 62)
$p = PenS (C 255 255 255 220) 8
$g.DrawLine($p, 256, 190, 256, 322); $p.Dispose()
$p = PenS (C 255 255 255 220) 8
$g.DrawLine($p, 190, 256, 322, 256); $p.Dispose()
FillCircle $g 256 256 12 (C 236 250 255)
Save-Tex 'basic_raft_glow'

# --- cannon (red-orange heavy) ---
$g = Begin-Tex 512 512; Draw-Plate $g
Draw-Well $g 256 256 118
Draw-Ring $g 256 256 146 26 (C 255 122 84)
foreach ($a in @(45, 135, 225, 315)) {
  $rad = [Math]::PI / 180.0 * $a
  Draw-Bolt $g (256 + [Math]::Cos($rad) * 196) (256 + [Math]::Sin($rad) * 196) (C 255 122 84)
}
$p = PenS (C 255 150 110 150) 6; StrokeCircle $g 256 256 108 $p; $p.Dispose()
# heavy shell vents at diagonals
foreach ($q in @(@(150,150), @(362,150), @(150,362), @(362,362))) {
  $b = Lin $g $q[0] $q[1] ($q[0] + 60) ($q[1] + 60) (C 255 170 120 200) (C 150 60 30 160)
  FillRP $g $q[0] $q[1] 60 20 8 $b; $b.Dispose()
}
Save-Tex 'cannon_raft'

$g = Begin-Tex 512 512
SoftBlob $g 256 256 140 (C 255 110 70 150)
FillCircle $g 256 256 64 (C 16 10 10)
$p = PenS (C 255 130 88) 10; StrokeCircle $g 256 256 72 $p; $p.Dispose()
# crosshair + shell
$p = PenS (C 255 220 190 230) 9; $g.DrawLine($p, 256, 160, 256, 352); $p.Dispose()
$p = PenS (C 255 220 190 230) 9; $g.DrawLine($p, 160, 256, 352, 256); $p.Dispose()
FillCircle $g 256 256 22 (C 255 250 230)
Save-Tex 'cannon_raft_glow'

# --- ricochet (cyan) ---
$g = Begin-Tex 512 512; Draw-Plate $g
Draw-Well $g 256 256 104
Draw-Ring $g 256 256 130 20 (C 88 226 255)
# bounce chevrons
foreach ($y in @(196, 256, 316)) {
  $p = PenS (C 88 226 255 190) 8
  $g.DrawLines($p, [System.Drawing.PointF[]]@((Pt 380 $y), (Pt 404 ($y + 22)), (Pt 380 ($y + 44))))
  $p.Dispose()
}
foreach ($y in @(196, 256, 316)) {
  $p = PenS (C 88 226 255 110) 6
  $g.DrawLines($p, [System.Drawing.PointF[]]@((Pt 132 $y), (Pt 108 ($y + 22)), (Pt 132 ($y + 44))))
  $p.Dispose()
}
Draw-CornerPip $g
Save-Tex 'ricochet_raft'

$g = Begin-Tex 512 512
SoftBlob $g 256 256 115 (C 88 226 255 130)
FillCircle $g 256 256 54 (C 8 16 24)
$p = PenS (C 88 226 255) 10; StrokeCircle $g 256 256 62 $p; $p.Dispose()
# bouncing arrow
$p = PenS (C 230 255 255) 12
$g.DrawLines($p, [System.Drawing.PointF[]]@((Pt 180 314), (Pt 256 238), (Pt 332 314)))
$p.Dispose()
$p = PenS (C 230 255 255) 12
$g.DrawLine($p, 256, 238, 256, 320); $p.Dispose()
FillCircle $g 256 238 14 (C 240 255 255)
Save-Tex 'ricochet_raft_glow'

# --- shotgun (teal / shell rack) ---
$g = Begin-Tex 512 512; Draw-Plate $g
Draw-Well $g 256 256 100
Draw-Ring $g 256 256 124 20 (C 86 220 208)
# 5 shell slots at bottom fan
$angles = @(-30, -15, 0, 15, 30)
foreach ($a in $angles) {
  $rad = [Math]::PI / 180.0 * ($a - 90)
  $cx = 256 + [Math]::Cos($rad) * 164
  $cy = 256 + [Math]::Sin($rad) * 164
  $p = PenS (C 86 220 208 170) 6; StrokeCircle $g $cx $cy 18 $p; $p.Dispose()
  FillCircle $g $cx $cy 8 (C 12 14 22)
}
Draw-CornerPip $g
Save-Tex 'shotgun_raft'

$g = Begin-Tex 512 512
SoftBlob $g 256 256 120 (C 86 220 208 130)
FillCircle $g 256 256 60 (C 8 18 18)
$p = PenS (C 86 220 208) 10; StrokeCircle $g 256 256 68 $p; $p.Dispose()
foreach ($a in @(-32, 0, 32)) {
  $rad = [Math]::PI / 180.0 * ($a - 90)
  FillCircle $g (256 + [Math]::Cos($rad) * 38) (256 + [Math]::Sin($rad) * 38) 13 (C 220 255 250)
}
Save-Tex 'shotgun_raft_glow'

# --- homing (gold / missile) ---
$g = Begin-Tex 512 512; Draw-Plate $g
Draw-Well $g 256 256 112
Draw-Ring $g 256 256 134 20 (C 255 208 92)
foreach ($a in @(45, 135, 225, 315)) {
  $rad = [Math]::PI / 180.0 * $a
  Draw-Bolt $g (256 + [Math]::Cos($rad) * 192) (256 + [Math]::Sin($rad) * 192) (C 255 208 92)
}
# diagonal circuit traces
foreach ($a in @(45, 135, 225, 315)) {
  $rad = [Math]::PI / 180.0 * $a
  $x1 = 256 + [Math]::Cos($rad) * 152; $y1 = 256 + [Math]::Sin($rad) * 152
  $x2 = 256 + [Math]::Cos($rad) * 170; $y2 = 256 + [Math]::Sin($rad) * 170
  $p = PenS (C 255 208 92 170) 5; $g.DrawLine($p, $x1, $y1, $x2, $y2); $p.Dispose()
}
Save-Tex 'homing_raft'

$g = Begin-Tex 512 512
SoftBlob $g 256 256 125 (C 255 208 92 140)
FillCircle $g 256 256 58 (C 16 12 4)
$p = PenS (C 255 208 92) 10; StrokeCircle $g 256 256 66 $p; $p.Dispose()
# missile silhouette pointing up
$pts = [System.Drawing.PointF[]]@((Pt 256 190), (Pt 286 264), (Pt 268 264), (Pt 268 318), (Pt 244 318), (Pt 244 264), (Pt 226 264))
$b = Lin $g 256 190 256 318 (C 255 250 210) (C 255 176 70)
$g.FillPolygon($b, $pts); $b.Dispose()
$p = PenS (C 120 70 20) 5; $g.DrawPolygon($p, $pts); $p.Dispose()
Save-Tex 'homing_raft_glow'

# ============================================================
# TURRET TEXTURES (512x512, center 256,256, +X = muzzle right)
# texture_span 32 -> 1 world px = 16 tex px
# ============================================================

# --- basic turret: round hub + single light-blue barrel ---
$g = Begin-Tex 512 512
# hub
FillCircle $g 232 256 86 (C 10 12 20)
$b = Lin $g 150 180 320 340 (C 96 108 142) (C 30 36 54)
FillCircle $g 232 256 74 $b; $b.Dispose()
$p = PenS (C 10 12 20) 8; StrokeCircle $g 232 256 74 $p; $p.Dispose()
$p = PenS (C 140 205 255) 12; StrokeCircle $g 232 256 52 $p; $p.Dispose()
FillCircle $g 232 256 30 (C 16 20 32)
$p = PenS (C 180 230 255) 6; StrokeCircle $g 232 256 30 $p; $p.Dispose()
FillCircle $g 232 256 12 (C 200 240 255)
SoftBlob $g 232 256 50 (C 140 205 255 90)
# barrel
$b = LinH $g 290 232 180 48 (C 108 120 156) (C 46 54 82)
FillRP $g 290 232 180 48 16 $b; $b.Dispose()
$p = PenS (C 8 10 18) 7; StrokeRP $g 290 232 180 48 16 $p; $p.Dispose()
$b = LinH $g 316 246 140 20 (C 14 16 26) (C 38 44 64)
FillRP $g 316 246 140 20 8 $b; $b.Dispose()
$p = PenS (C 140 205 255 200) 5; $g.DrawLine($p, 430, 234, 430, 278); $p.Dispose()
SoftBlob $g 470 256 34 (C 150 215 255 130)
Save-Tex 'basic_turret'

# --- cannon turret: big octagonal hub + heavy short barrel ---
$g = Begin-Tex 512 512
FillCircle $g 236 256 96 (C 10 8 8)
$b = Lin $g 150 170 330 350 (C 120 92 80) (C 40 28 26)
FillCircle $g 236 256 84 $b; $b.Dispose()
$p = PenS (C 10 8 8) 8; StrokeCircle $g 236 256 84 $p; $p.Dispose()
$p = PenS (C 255 122 84) 13; StrokeCircle $g 236 256 60 $p; $p.Dispose()
FillCircle $g 236 256 32 (C 20 12 10)
$p = PenS (C 255 160 110) 6; StrokeCircle $g 236 256 32 $p; $p.Dispose()
FillCircle $g 236 256 13 (C 255 220 180)
# barrel: thick, short, muzzle brake slots
$b = LinH $g 286 200 210 112 (C 116 106 104) (C 48 44 46)
FillRP $g 286 200 206 112 22 $b; $b.Dispose()
$p = PenS (C 8 8 10) 8; StrokeRP $g 286 200 206 112 22 $p; $p.Dispose()
$b = LinH $g 330 224 150 24 (C 10 10 14) (C 44 40 44)
FillRP $g 330 224 150 24 10 $b; $b.Dispose()
foreach ($x in @(332, 368, 404)) {
  FillRP $g $x 246 22 20 5 (C 255 140 90)
}
$p = PenS (C 255 140 90 170) 6; $g.DrawLine($p, 300, 214, 470, 214); $p.Dispose()
$p = PenS (C 255 140 90 170) 6; $g.DrawLine($p, 300, 298, 470, 298); $p.Dispose()
SoftBlob $g 494 256 40 (C 255 130 80 140)
Save-Tex 'cannon_turret'

# --- ricochet turret: hub + two prongs with cyan cores ---
$g = Begin-Tex 512 512
FillCircle $g 224 256 80 (C 8 12 18)
$b = Lin $g 150 180 300 340 (C 86 106 128) (C 24 34 48)
FillCircle $g 224 256 68 $b; $b.Dispose()
$p = PenS (C 8 12 18) 8; StrokeCircle $g 224 256 68 $p; $p.Dispose()
$p = PenS (C 88 226 255) 12; StrokeCircle $g 224 256 46 $p; $p.Dispose()
FillCircle $g 224 256 26 (C 14 22 30)
$p = PenS (C 150 240 255) 6; StrokeCircle $g 224 256 26 $p; $p.Dispose()
FillCircle $g 224 256 11 (C 210 250 255)
foreach ($y in @(212, 300)) {
  $b = LinH $g 286 $y 184 44 (C 96 114 140) (C 38 52 72)
  FillRP $g 286 $y 184 44 14 $b; $b.Dispose()
  $p = PenS (C 8 10 18) 7; StrokeRP $g 286 $y 184 44 14 $p; $p.Dispose()
  $b = LinH $g 306 ($y + 12) 150 20 (C 10 18 26) (C 30 44 58)
  FillRP $g 306 ($y + 12) 150 20 8 $b; $b.Dispose()
  $p = PenS (C 88 226 255 200) 5; $g.DrawLine($p, 330, $y + 22, 452, $y + 22); $p.Dispose()
  SoftBlob $g 462 ($y + 22) 28 (C 100 230 255 130)
}
# center prong
$b = LinH $g 286 246 120 20 (C 88 226 255 200) (C 88 226 255 60)
FillRP $g 286 246 120 20 9 $b; $b.Dispose()
Save-Tex 'ricochet_turret'

Write-Host 'WEAPON ART DONE'
