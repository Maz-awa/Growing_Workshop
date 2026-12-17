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

