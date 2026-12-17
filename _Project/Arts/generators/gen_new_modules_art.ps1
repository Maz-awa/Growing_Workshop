. "$PSScriptRoot\rw_helpers.ps1"
$TEX = $RAFTS

# ---------- drone base ----------
function Body-DroneBase {
    $t = Begin-Tex 512 512; $g = $t.g
    Draw-Plate $g
    Draw-Rivet $g 84 84; Draw-Rivet $g 428 84; Draw-Rivet $g 84 428; Draw-Rivet $g 428 428
    # outer ring
    $w = Solid (C 14 20 30); FillCircle $g 256 256 158 $w; $w.Dispose()
    $ring = Solid (C 86 214 240); FillCircle $g 256 256 142 $ring; $ring.Dispose()
    $w2 = Solid (C 10 15 24); FillCircle $g 256 256 120 $w2; $w2.Dispose()
    # inner faint ring
    $p = PenS (C 70 150 190 170) 5; StrokeCircle $g 256 256 100 $p; $p.Dispose()
    # three drone triangles
    $cols = @(@(120, 240, 255), @(120, 240, 255), @(120, 240, 255))
    $angs = @(-90, 30, 150)
    for ($i = 0; $i -lt 3; $i++) {
        $a = $angs[$i] * [math]::PI / 180.0
        $cx = 256 + [math]::Cos($a) * 88
        $cy = 256 + [math]::Sin($a) * 88
        $pts = @(
            ($cx + [math]::Cos($a) * 26), ($cy + [math]::Sin($a) * 26),
            ($cx + [math]::Cos($a + 2.4) * 20), ($cy + [math]::Sin($a + 2.4) * 20),
            ($cx + [math]::Cos($a + 3.9) * 20), ($cy + [math]::Sin($a + 3.9) * 20)
        )
        FillPts $g ([double[]]$pts) (C 120 232 255)
        # link line to center
        $p2 = PenS (C 70 150 190 150) 4
        $g.DrawLine($p2, [System.Drawing.PointF]::new(256, 256), [System.Drawing.PointF]::new([float]$cx, [float]$cy))
        $p2.Dispose()
    }
    # center hub
    $w3 = Solid (C 12 18 28); FillCircle $g 256 256 36 $w3; $w3.Dispose()
    $r2 = Solid (C 150 236 255); FillCircle $g 256 256 20 $r2; $r2.Dispose()
    $dot = Solid (C 255 255 255); FillCircle $g 256 256 9 $dot; $dot.Dispose()
    Save-Tex $t $TEX 'drone_base_raft.png'
}
function Glow-DroneBase {
    $t = Begin-Tex 512 512; $g = $t.g
    SoftBlob $g 256 256 120 (C 90 220 255 150)
    $dot = Solid (C 220 250 255); FillCircle $g 256 256 22 $dot; $dot.Dispose()
    Save-Tex $t $TEX 'drone_base_raft_glow.png'
}

# ---------- curse field ----------
function Body-CurseField {
    $t = Begin-Tex 512 512; $g = $t.g
    Draw-Plate $g
    Draw-Rivet $g 84 84; Draw-Rivet $g 428 84; Draw-Rivet $g 84 428; Draw-Rivet $g 428 428
    $w = Solid (C 16 12 26); FillCircle $g 256 256 158 $w; $w.Dispose()
    $ring = Solid (C 170 110 245); FillCircle $g 256 256 142 $ring; $ring.Dispose()
    $w2 = Solid (C 12 8 22); FillCircle $g 256 256 122 $w2; $w2.Dispose()
    # rune diamonds around
    for ($k = 0; $k -lt 8; $k++) {
        $a = $k * 45.0 * [math]::PI / 180.0
        $cx = 256 + [math]::Cos($a) * 106
        $cy = 256 + [math]::Sin($a) * 106
        $pts = @(($cx), ($cy - 13), ($cx + 13), ($cy), ($cx), ($cy + 13), ($cx - 13), ($cy))
        FillPts $g ([double[]]$pts) (C 210 160 255)
    }
    # hexagram sigil
    $pn = PenS (C 190 130 255 220) 5
    for ($k = 0; $k -lt 2; $k++) {
        $tri = New-Object 'System.Collections.Generic.List[System.Drawing.PointF]'
        for ($j = 0; $j -lt 3; $j++) {
            $a = ($k * 60.0 + $j * 120.0 - 90.0) * [math]::PI / 180.0
            $tri.Add([System.Drawing.PointF]::new([float](256 + [math]::Cos($a) * 70), [float](256 + [math]::Sin($a) * 70)))
        }
        $g.DrawPolygon($pn, $tri.ToArray())
    }
    $pn.Dispose()
    # center eye
    $w3 = Solid (C 10 6 20); FillCircle $g 256 256 34 $w3; $w3.Dispose()
    $e = Solid (C 200 140 255); FillCircle $g 256 256 20 $e; $e.Dispose()
    $core = Solid (C 255 240 255); FillCircle $g 256 256 9 $core; $core.Dispose()
    Save-Tex $t $TEX 'curse_field_raft.png'
}
function Glow-CurseField {
    $t = Begin-Tex 512 512; $g = $t.g
    SoftBlob $g 256 256 120 (C 170 100 255 160)
    $p = PenS (C 220 170 255 230) 6; StrokeCircle $g 256 256 70 $p; $p.Dispose()
    $dot = Solid (C 245 230 255); FillCircle $g 256 256 18 $dot; $dot.Dispose()
    Save-Tex $t $TEX 'curse_field_raft_glow.png'
}

# ---------- close-in cannon ----------
function Body-CloseIn {
    $t = Begin-Tex 512 512; $g = $t.g
    Draw-Plate $g
    Draw-Rivet $g 84 84; Draw-Rivet $g 428 84; Draw-Rivet $g 84 428; Draw-Rivet $g 428 428
    $w = Solid (C 16 18 28); FillCircle $g 256 256 158 $w; $w.Dispose()
    $ring = Solid (C 255 150 70); FillCircle $g 256 256 142 $ring; $ring.Dispose()
    $w2 = Solid (C 12 14 22); FillCircle $g 256 256 122 $w2; $w2.Dispose()
    # radar rings
    $p = PenS (C 255 170 95 200) 6; StrokeCircle $g 256 256 92 $p; $p.Dispose()
    $p = PenS (C 255 170 95 150) 4; StrokeCircle $g 256 256 58 $p; $p.Dispose()
    # radar cross
    $pn = PenS (C 255 170 95 170) 4
    $g.DrawLine($pn, 170, 256, 342, 256)
    $g.DrawLine($pn, 256, 170, 256, 342)
    $pn.Dispose()
    # radar sweep wedge
    $wedge = @(256.0, 256.0, 256.0, 164.0, 320.0, 200.0)
    $bw = Solid (C 255 170 95 90)
    $pts = New-Object 'System.Collections.Generic.List[System.Drawing.PointF]'
    for ($i = 0; $i -lt $wedge.Length; $i += 2) { $pts.Add([System.Drawing.PointF]::new([float]$wedge[$i], [float]$wedge[$i + 1])) }
    $g.FillPolygon($bw, $pts.ToArray()); $bw.Dispose()
    # center
    $c = Solid (C 255 200 130); FillCircle $g 256 256 24 $c; $c.Dispose()
    $dot = Solid (C 40 24 16); FillCircle $g 256 256 10 $dot; $dot.Dispose()
    # four sensor dots on diagonals
    foreach ($d in @(@(150,150),@(362,150),@(150,362),@(362,362))) {
        $b = Solid (C 255 150 70); FillCircle $g $d[0] $d[1] 12 $b; $b.Dispose()
    }
    Save-Tex $t $TEX 'close_in_raft.png'
}
function Glow-CloseIn {
    $t = Begin-Tex 512 512; $g = $t.g
    SoftBlob $g 256 256 120 (C 255 150 70 150)
    $p = PenS (C 255 200 150 220) 5; StrokeCircle $g 256 256 60 $p; $p.Dispose()
    Save-Tex $t $TEX 'close_in_raft_glow.png'
}
function Turret-CloseIn {
    $t = Begin-Tex 512 512; $g = $t.g
    # hub
    $w = Solid (C 12 14 22); FillCircle $g 150 256 96 $w; $w.Dispose()
    $ring = Solid (C 255 150 70); FillCircle $g 150 256 82 $ring; $ring.Dispose()
    $w2 = Solid (C 14 16 26); FillCircle $g 150 256 64 $w2; $w2.Dispose()
    $hub = Solid (C 255 190 110); FillCircle $g 150 256 32 $hub; $hub.Dispose()
    $dot = Solid (C 40 24 16); FillCircle $g 150 256 14 $dot; $dot.Dispose()
    # barrel housing
    $b = Lin $g 220 214 430 214 (C 62 66 84) (C 30 32 44)
    FillRP $g 214 214 176 84 26 $b; $b.Dispose()
    $pen = PenS (C 12 12 18) 8; StrokeRP $g 214 214 176 84 26 $pen; $pen.Dispose()
    # 3 barrels
    foreach ($y in @(234, 256, 278)) {
        $b2 = Lin $g 330 $y 470 $y (C 70 74 92) (C 36 38 52)
        FillRP $g 330 ($y - 7) 140 14 6 $b2; $b2.Dispose()
        $pen2 = PenS (C 10 10 16) 5; StrokeRP $g 330 ($y - 7) 140 14 6 $pen2; $pen2.Dispose()
        $tip = Solid (C 255 170 90); FillCircle $g 470 $y 10 $tip; $tip.Dispose()
    }
    # ammo belt box on top
    $ab = Solid (C 36 40 54); FillRP $g 250 156 120 44 16 $ab; $ab.Dispose()
    $ap = PenS (C 255 150 70) 5; StrokeRP $g 250 156 120 44 16 $ap; $ap.Dispose()
    Save-Tex $t $TEX 'close_in_turret.png'
}

Body-DroneBase
Glow-DroneBase
Body-CurseField
Glow-CurseField
Body-CloseIn
Glow-CloseIn
Turret-CloseIn
'NEW MODULES ART DONE'
