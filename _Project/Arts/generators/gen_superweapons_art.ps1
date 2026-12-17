. "$PSScriptRoot\rw_helpers.ps1"

$TEX = $RAFTS

function Draw-Node($g, [single]$x, [single]$y, [single]$rOut, $ringCol, $coreCol) {
    $b = Solid (C 12 14 22); FillCircle $g $x $y $rOut $b; $b.Dispose()
    $pn = PenS $ringCol 5; StrokeCircle $g $x $y ($rOut * 0.6) $pn; $pn.Dispose()
    $b = Solid $coreCol; FillCircle $g $x $y ($rOut * 0.3) $b; $b.Dispose()
}

# =========================================================
# 1) pentagon laser array
# =========================================================
$gold = C 255 200 96
$goldHi = C 255 240 190
$t = Begin-Tex 512 512; $g = $t.g
Draw-Plate $g
foreach ($rv in @(@(84,84),@(428,84),@(84,428),@(428,428))) { Draw-Rivet $g $rv[0] $rv[1] }
$b = Solid (C 14 16 26); FillCircle $g 256 256 150 $b; $b.Dispose()
$pn = PenS $gold 22; StrokeCircle $g 256 256 128 $pn; $pn.Dispose()
$pn = PenS (C 255 236 170 150) 5; $g.DrawArc($pn, 135, 135, 242, 242, 195, 95); $pn.Dispose()
$b = Solid (C 8 10 18); FillCircle $g 256 256 104 $b; $b.Dispose()
$pn = PenS (C 255 180 60 190) 4; StrokeCircle $g 256 256 88 $pn; $pn.Dispose()
$pts = @()
for ($k = 0; $k -lt 5; $k++) { $pts += (P 256 256 (-90 + 72 * $k) 86) }
$pn = PenS (C 255 220 150 140) 4
for ($k = 0; $k -lt 5; $k++) { $g.DrawLine($pn, $pts[$k], $pts[($k + 1) % 5]) }
$pn.Dispose()
for ($k = 0; $k -lt 5; $k++) { Draw-Node $g $pts[$k].X $pts[$k].Y 20 $gold $goldHi }
for ($k = 0; $k -lt 5; $k++) {
    $ang = -90 + 72 * $k
    $p1 = P 256 256 $ang 148
    $p2 = P 256 256 $ang 174
    $pn = PenS (C 255 190 80 210) 7; $g.DrawLine($pn, $p1, $p2); $pn.Dispose()
    $pn = PenS $goldHi 2; $g.DrawLine($pn, $p1, $p2); $pn.Dispose()
    $b = Solid (C 255 230 160); FillCircle $g $p2.X $p2.Y 8 $b; $b.Dispose()
}
Save-Tex $t $TEX 'pentagon_laser_raft.png'

$t = Begin-Tex 512 512; $g = $t.g
$b = Solid (C 255 170 60 34); FillCircle $g 256 256 172 $b; $b.Dispose()
SoftBlob $g 256 256 112 (C 255 170 60 120)
for ($k = 0; $k -lt 5; $k++) {
    $ang = -90 + 72 * $k
    $p1 = P 256 256 $ang 40
    $p2 = P 256 256 $ang 150
    $pn = PenS (C 255 210 120 90) 6; $g.DrawLine($pn, $p1, $p2); $pn.Dispose()
    $pn = PenS (C 255 240 190 140) 2; $g.DrawLine($pn, $p1, $p2); $pn.Dispose()
    $p = P 256 256 $ang 86
    $b = Solid (C 255 240 190 200); FillCircle $g $p.X $p.Y 26 $b; $b.Dispose()
    $b = Solid (C 255 250 220 255); FillCircle $g $p.X $p.Y 10 $b; $b.Dispose()
}
$b = Solid (C 255 245 210 255); FillCircle $g 256 256 26 $b; $b.Dispose()
Save-Tex $t $TEX 'pentagon_laser_raft_glow.png'

# =========================================================
# 2) killshot base
# =========================================================
$red = C 255 96 90
$redHi = C 255 235 220
$t = Begin-Tex 512 512; $g = $t.g
Draw-Plate $g
foreach ($rv in @(@(84,84),@(428,84),@(84,428),@(428,428))) { Draw-Rivet $g $rv[0] $rv[1] }
$b = Solid (C 22 10 12); FillCircle $g 256 256 150 $b; $b.Dispose()
$pn = PenS $red 20; StrokeCircle $g 256 256 128 $pn; $pn.Dispose()
$pn = PenS (C 255 160 150 150) 5; $g.DrawArc($pn, 135, 135, 242, 242, 195, 95); $pn.Dispose()
$b = Solid (C 10 8 12); FillCircle $g 256 256 106 $b; $b.Dispose()
$pn = PenS (C 255 120 110 190) 5
$g.DrawLine($pn, (Pt 256 174), (Pt 256 224))
$g.DrawLine($pn, (Pt 256 288), (Pt 256 338))
$g.DrawLine($pn, (Pt 174 256), (Pt 224 256))
$g.DrawLine($pn, (Pt 288 256), (Pt 338 256))
$pn.Dispose()
$pn = PenS $red 8; StrokeCircle $g 256 256 34 $pn; $pn.Dispose()
$b = Solid $redHi; FillCircle $g 256 256 12 $b; $b.Dispose()
for ($k = 0; $k -lt 8; $k++) {
    $ang = 22.5 + 45 * $k
    $p1 = P 256 256 $ang 142
    $p2 = P 256 256 $ang 170
    $pn = PenS (C 255 120 110 200) 6; $g.DrawLine($pn, $p1, $p2); $pn.Dispose()
}
Save-Tex $t $TEX 'killshot_raft.png'

$t = Begin-Tex 512 512; $g = $t.g
SoftBlob $g 256 256 122 (C 255 90 80 110)
$pn = PenS (C 255 170 160 150) 5; StrokeCircle $g 256 256 70 $pn; $pn.Dispose()
$pn = PenS (C 255 200 190 120) 3
$g.DrawLine($pn, (Pt 256 96), (Pt 256 416))
$g.DrawLine($pn, (Pt 96 256), (Pt 416 256))
$pn.Dispose()
$b = Solid (C 255 240 230 220); FillCircle $g 256 256 24 $b; $b.Dispose()
Save-Tex $t $TEX 'killshot_raft_glow.png'

# =========================================================
# 3) barrage base
# =========================================================
$or = C 255 150 60
$orHi = C 255 228 160
$t = Begin-Tex 512 512; $g = $t.g
Draw-Plate $g
foreach ($rv in @(@(84,84),@(428,84),@(84,428),@(428,428))) { Draw-Rivet $g $rv[0] $rv[1] }
$b = Solid (C 22 14 10); FillCircle $g 256 256 150 $b; $b.Dispose()
$pn = PenS $or 18; StrokeCircle $g 256 256 126 $pn; $pn.Dispose()
$pn = PenS (C 255 210 140 150) 5; $g.DrawArc($pn, 137, 137, 238, 238, 195, 95); $pn.Dispose()
$b = Solid (C 12 8 6); FillCircle $g 256 256 104 $b; $b.Dispose()
foreach ($gx in @(-44, 0, 44)) {
    foreach ($gy in @(-44, 0, 44)) {
        $x = 256 + $gx
        $y = 256 + $gy
        $b = Solid (C 14 10 8); FillCircle $g $x $y 17 $b; $b.Dispose()
        $pn = PenS (C 255 170 80 220) 4; StrokeCircle $g $x $y 11 $pn; $pn.Dispose()
        $b = Solid $orHi; FillCircle $g $x $y 4 $b; $b.Dispose()
    }
}
$pn = PenS (C 255 180 90 200) 4
for ($k = 0; $k -lt 4; $k++) {
    $ang = 45 + 90 * $k
    $p1 = P 256 256 $ang 142
    $p2 = P 256 256 $ang 168
    $pn2 = PenS (C 255 180 90 200) 6; $g.DrawLine($pn2, $p1, $p2); $pn2.Dispose()
}
$pn.Dispose()
Save-Tex $t $TEX 'barrage_raft.png'

$t = Begin-Tex 512 512; $g = $t.g
SoftBlob $g 256 256 120 (C 255 140 50 110)
foreach ($gx in @(-44, 0, 44)) {
    foreach ($gy in @(-44, 0, 44)) {
        $b = Solid (C 255 200 120 130); FillCircle $g (256 + $gx) (256 + $gy) 20 $b; $b.Dispose()
        $b = Solid (C 255 240 200 200); FillCircle $g (256 + $gx) (256 + $gy) 6 $b; $b.Dispose()
    }
}
$b = Solid (C 255 245 210 240); FillCircle $g 256 256 12 $b; $b.Dispose()
Save-Tex $t $TEX 'barrage_raft_glow.png'

# =========================================================
# 4) nuke base
# =========================================================
$ice = C 170 232 255
$iceMid = C 100 160 210
$iceHi = C 245 252 255
$t = Begin-Tex 512 512; $g = $t.g
Draw-Plate $g
foreach ($rv in @(@(84,84),@(428,84),@(84,428),@(428,428))) { Draw-Rivet $g $rv[0] $rv[1] }
$b = Solid (C 10 16 24); FillCircle $g 256 256 152 $b; $b.Dispose()
$pn = PenS $ice 22; StrokeCircle $g 256 256 132 $pn; $pn.Dispose()
$pn = PenS (C 220 245 255 150) 5; $g.DrawArc($pn, 129, 129, 254, 254, 195, 95); $pn.Dispose()
$b = Solid (C 6 10 16); FillCircle $g 256 256 108 $b; $b.Dispose()
$state = $g.Save()
$g.TranslateTransform(256, 256)
for ($k = 0; $k -lt 3; $k++) {
    $g.RotateTransform(60)
    $pn = PenS (C 170 232 255 120) 4
    $g.DrawEllipse($pn, -76, -27, 152, 54)
    $pn.Dispose()
}
$g.Restore($state)
$pn = PenS $iceMid 6; StrokeCircle $g 256 256 34 $pn; $pn.Dispose()
$b = Solid $ice; FillCircle $g 256 256 20 $b; $b.Dispose()
$b = Solid $iceHi; FillCircle $g 256 256 9 $b; $b.Dispose()
Save-Tex $t $TEX 'nuke_raft.png'

$t = Begin-Tex 512 512; $g = $t.g
$b = Solid (C 170 232 255 36); FillCircle $g 256 256 180 $b; $b.Dispose()
SoftBlob $g 256 256 140 (C 170 232 255 130)
$pn = PenS (C 210 240 255 140) 5; StrokeCircle $g 256 256 76 $pn; $pn.Dispose()
$b = Solid (C 210 240 255 200); FillCircle $g 256 256 40 $b; $b.Dispose()
$b = Solid (C 255 255 255 240); FillCircle $g 256 256 20 $b; $b.Dispose()
Save-Tex $t $TEX 'nuke_raft_glow.png'

# =========================================================
# turrets
# =========================================================
# killshot turret
$t = Begin-Tex 512 512; $g = $t.g
$b = Solid (C 20 10 12); FillCircle $g 150 256 96 $b; $b.Dispose()
$pn = PenS $red 18; StrokeCircle $g 150 256 74 $pn; $pn.Dispose()
$b = Solid (C 10 8 12); FillCircle $g 150 256 56 $b; $b.Dispose()
$pn = PenS (C 255 150 140 180) 5; StrokeCircle $g 150 256 36 $pn; $pn.Dispose()
$b = Solid $redHi; FillCircle $g 150 256 12 $b; $b.Dispose()
$b = Lin $g 240 216 240 296 (C 70 52 56) (C 30 22 26); FillRP $g 236 216 234 80 18 $b; $b.Dispose()
$pn = PenS (C 255 110 100) 6; StrokeRP $g 236 216 234 80 18 $pn; $pn.Dispose()
$b = Solid (C 10 8 12); FillRP $g 262 240 170 32 14 $b; $b.Dispose()
for ($i = 0; $i -lt 4; $i++) {
    $x = 286 + $i * 36
    $b = Solid (C 255 120 100); FillRP $g $x 226 10 60 4 $b; $b.Dispose()
}
$b = Solid (C 18 10 12); FillCircle $g 448 256 42 $b; $b.Dispose()
$pn = PenS $red 10; StrokeCircle $g 448 256 30 $pn; $pn.Dispose()
$b = Solid $redHi; FillCircle $g 448 256 11 $b; $b.Dispose()
$pn = PenS (C 255 130 120 160) 4
$g.DrawLine($pn, (Pt 250 206), (Pt 430 206))
$g.DrawLine($pn, (Pt 250 306), (Pt 430 306))
$pn.Dispose()
Save-Tex $t $TEX 'killshot_turret.png'

# barrage turret
$t = Begin-Tex 512 512; $g = $t.g
$b = Solid (C 20 14 10); FillCircle $g 150 256 94 $b; $b.Dispose()
$pn = PenS $or 16; StrokeCircle $g 150 256 74 $pn; $pn.Dispose()
$b = Solid (C 10 8 6); FillCircle $g 150 256 54 $b; $b.Dispose()
$pn = PenS (C 255 200 130 180) 5; StrokeCircle $g 150 256 34 $pn; $pn.Dispose()
$b = Solid $orHi; FillCircle $g 150 256 11 $b; $b.Dispose()
$b = Lin $g 240 196 240 316 (C 80 60 40) (C 34 26 18); FillRP $g 236 196 208 120 22 $b; $b.Dispose()
$pn = PenS (C 255 170 80) 6; StrokeRP $g 236 196 208 120 22 $pn; $pn.Dispose()
for ($i = 0; $i -lt 3; $i++) {
    $y = 208 + $i * 32
    $b = Solid (C 10 8 6); FillRP $g 252 $y 176 26 12 $b; $b.Dispose()
    $pn = PenS (C 255 180 90 200) 3; $g.DrawLine($pn, (Pt 262 ($y + 13)), (Pt 418 ($y + 13))); $pn.Dispose()
    $b = Solid (C 12 8 6); FillCircle $g 428 ($y + 13) 14 $b; $b.Dispose()
    $pn = PenS (C 255 200 130 220) 4; StrokeCircle $g 428 ($y + 13) 9 $pn; $pn.Dispose()
}
Save-Tex $t $TEX 'barrage_turret.png'

# nuke turret
$t = Begin-Tex 512 512; $g = $t.g
$b = Solid (C 10 16 24); FillCircle $g 150 256 102 $b; $b.Dispose()
$pn = PenS $ice 16; StrokeCircle $g 150 256 80 $pn; $pn.Dispose()
$pn = PenS (C 140 200 240 170) 4; StrokeCircle $g 150 256 58 $pn; $pn.Dispose()
$b = Solid $iceHi; FillCircle $g 150 256 14 $b; $b.Dispose()
$b = Lin $g 240 190 240 322 (C 60 76 96) (C 30 38 52); FillRP $g 238 190 210 132 26 $b; $b.Dispose()
$pn = PenS (C 170 232 255) 6; StrokeRP $g 238 190 210 132 26 $pn; $pn.Dispose()
$pn = PenS (C 170 232 255 150) 4
for ($i = 0; $i -lt 3; $i++) {
    $x = 286 + $i * 34
    $g.DrawLine($pn, (Pt $x 198), (Pt $x 314))
}
$pn.Dispose()
$b = Solid (C 8 14 22); FillCircle $g 448 256 58 $b; $b.Dispose()
$pn = PenS $ice 12; StrokeCircle $g 448 256 44 $pn; $pn.Dispose()
$pn = PenS (C 140 200 240 170) 6; StrokeCircle $g 448 256 26 $pn; $pn.Dispose()
$b = Solid $iceHi; FillCircle $g 448 256 15 $b; $b.Dispose()
Save-Tex $t $TEX 'nuke_turret.png'

Write-Host 'ALL SUPERWEAPON ART DONE'
