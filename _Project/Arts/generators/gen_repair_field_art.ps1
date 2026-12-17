. "$PSScriptRoot\rw_helpers.ps1"

$TEX = $RAFTS
$green = C 110 240 176
$greenHi = C 210 255 232
$greenDark = C 18 60 46

# =========================================================
# repair_field_raft.png : body
# =========================================================
$t = Begin-Tex 512 512; $g = $t.g
Draw-Plate $g
foreach ($rv in @(@(84,84),@(428,84),@(84,428),@(428,428))) { Draw-Rivet $g $rv[0] $rv[1] }
$b = Solid (C 10 24 20); FillCircle $g 256 256 152 $b; $b.Dispose()
$pn = PenS $green 22; StrokeCircle $g 256 256 128 $pn; $pn.Dispose()
$pn = PenS (C 190 255 220 150) 5; $g.DrawArc($pn, 135, 135, 242, 242, 195, 95); $pn.Dispose()
$b = Solid (C 6 18 14); FillCircle $g 256 256 104 $b; $b.Dispose()
$pn = PenS (C 80 200 150 190) 4; StrokeCircle $g 256 256 86 $pn; $pn.Dispose()

# center cross (health)
$b = Solid $greenDark; FillRP $g 236 186 40 140 12 $b; FillRP $g 186 236 140 40 12 $b; $b.Dispose()
$b = Solid $green; FillRP $g 242 192 28 128 9 $b; FillRP $g 192 242 128 28 9 $b; $b.Dispose()
$b = Solid $greenHi; FillRP $g 250 200 12 112 6 $b; FillRP $g 200 250 112 12 6 $b; $b.Dispose()

# 4 diagonal emitters
for ($k = 0; $k -lt 4; $k++) {
    $ang = 45 + 90 * $k
    $p1 = P 256 256 $ang 144
    $p2 = P 256 256 $ang 172
    $pn = PenS $green 9; $g.DrawLine($pn, $p1, $p2); $pn.Dispose()
    $pn = PenS $greenHi 3; $g.DrawLine($pn, $p1, $p2); $pn.Dispose()
    $b = Solid (C 12 24 20); FillCircle $g $p2.X $p2.Y 16 $b; $b.Dispose()
    $pn = PenS $green 5; StrokeCircle $g $p2.X $p2.Y 16 $pn; $pn.Dispose()
    $b = Solid $greenHi; FillCircle $g $p2.X $p2.Y 6 $b; $b.Dispose()
}
Save-Tex $t $TEX 'repair_field_raft.png'

# =========================================================
# repair_field_raft_glow.png
# =========================================================
$t = Begin-Tex 512 512; $g = $t.g
SoftBlob $g 256 256 126 (C 90 230 170 115)
$pn = PenS (C 170 255 215 150) 5; StrokeCircle $g 256 256 72 $pn; $pn.Dispose()
$pn = PenS (C 130 240 186 90) 4; StrokeCircle $g 256 256 96 $pn; $pn.Dispose()
$b = Solid (C 190 255 225 190); FillRP $g 240 196 32 120 8 $b; FillRP $g 196 240 120 32 8 $b; $b.Dispose()
$b = Solid (C 245 255 248 235); FillRP $g 248 206 16 100 6 $b; FillRP $g 206 248 100 16 6 $b; $b.Dispose()
for ($k = 0; $k -lt 4; $k++) {
    $ang = 45 + 90 * $k
    $p = P 256 256 $ang 84
    $b = Solid (C 210 255 235 220); FillCircle $g $p.X $p.Y 10 $b; $b.Dispose()
}
Save-Tex $t $TEX 'repair_field_raft_glow.png'
Write-Host 'ALL DONE'
