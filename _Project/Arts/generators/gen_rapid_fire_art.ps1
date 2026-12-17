. "$PSScriptRoot\rw_helpers.ps1"

$TEX = $RAFTS
$lime = C 176 255 104
$limeHi = C 236 255 200

# ---- body ----
$t = Begin-Tex 512 512; $g = $t.g
Draw-Plate $g
foreach ($rv in @(@(84,84),@(428,84),@(84,428),@(428,428))) { Draw-Rivet $g $rv[0] $rv[1] }
$b = Solid (C 16 22 26); FillCircle $g 256 256 150 $b; $b.Dispose()
$pn = PenS $lime 20; StrokeCircle $g 256 256 128 $pn; $pn.Dispose()
$pn = PenS (C 220 255 170 150) 5; $g.DrawArc($pn, 135, 135, 242, 242, 195, 95); $pn.Dispose()
$b = Solid (C 10 14 16); FillCircle $g 256 256 108 $b; $b.Dispose()
# revolver drum: 6 chambers
for ($k = 0; $k -lt 6; $k++) {
    $ang = 30 + 60 * $k
    $p = P 256 256 $ang 62
    $b = Solid (C 12 16 18); FillCircle $g $p.X $p.Y 22 $b; $b.Dispose()
    $pn = PenS (C 150 230 100 200) 5; StrokeCircle $g $p.X $p.Y 16 $pn; $pn.Dispose()
    $b = Solid (C 60 90 50); FillCircle $g $p.X $p.Y 7 $b; $b.Dispose()
}
$pn = PenS $lime 8; StrokeCircle $g 256 256 30 $pn; $pn.Dispose()
$b = Solid $limeHi; FillCircle $g 256 256 10 $b; $b.Dispose()
# small ammo ticks on left/right
$pn = PenS (C 150 230 100 170) 5
$g.DrawLine($pn, (Pt 150 216), (Pt 150 296))
$g.DrawLine($pn, (Pt 362 216), (Pt 362 296))
$pn.Dispose()
Save-Tex $t $TEX 'rapid_fire_raft.png'

# ---- glow ----
$t = Begin-Tex 512 512; $g = $t.g
SoftBlob $g 256 256 120 (C 170 255 90 110)
$pn = PenS (C 210 255 170 150) 5; StrokeCircle $g 256 256 78 $pn; $pn.Dispose()
foreach ($dx in @(-26, 0, 26)) {
    $pn = PenS (C 230 255 190 190) 5
    $g.DrawLine($pn, (Pt (256 + $dx - 10) 238), (Pt (256 + $dx + 8) 256))
    $g.DrawLine($pn, (Pt (256 + $dx + 8) 256), (Pt (256 + $dx - 10) 274))
    $pn.Dispose()
}
$b = Solid (C 240 255 220 230); FillCircle $g 256 256 18 $b; $b.Dispose()
Save-Tex $t $TEX 'rapid_fire_raft_glow.png'

# ---- turret ----
$t = Begin-Tex 512 512; $g = $t.g
$b = Solid (C 14 18 22); FillCircle $g 150 256 96 $b; $b.Dispose()
$pn = PenS (C 176 255 104) 12; StrokeCircle $g 150 256 76 $pn; $pn.Dispose()
$pn = PenS (C 226 255 180 140) 4; $g.DrawArc($pn, 86, 192, 128, 128, 195, 95); $pn.Dispose()
$b = Solid (C 10 12 16); FillCircle $g 150 256 52 $b; $b.Dispose()
$pn = PenS (C 150 230 100 170) 4; StrokeCircle $g 150 256 40 $pn; $pn.Dispose()
$b = Solid (C 230 255 190); FillCircle $g 150 256 14 $b; $b.Dispose()
# housing
$hb = Lin $g 0 196 0 316 (C 52 60 74) (C 24 30 40)
FillRP $g 238 196 104 120 22 $hb
$hb.Dispose()
$pn = PenS (C 8 10 14) 7; StrokeRP $g 238 196 104 120 22 $pn; $pn.Dispose()
# three barrels
foreach ($by in @(224, 256, 288)) {
    $bb = Lin $g 0 ($by - 12) 0 ($by + 12) (C 58 68 84) (C 26 32 44)
    FillRP $g 330 ($by - 11) 148 22 11 $bb
    $bb.Dispose()
    $pn = PenS (C 8 10 14) 5; StrokeRP $g 330 ($by - 11) 148 22 11 $pn; $pn.Dispose()
    $pn = PenS (C 150 230 100 200) 3
    $g.DrawLine($pn, (Pt 344 $by), (Pt 462 $by))
    $pn.Dispose()
    $pn = PenS (C 176 255 104) 5
    $g.DrawArc($pn, 450, ($by - 14), 28, 28, -80, 160)
    $pn.Dispose()
}
Save-Tex $t $TEX 'rapid_fire_turret.png'

'RAPID FIRE ART DONE'
