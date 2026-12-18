Add-Type -AssemblyName System.Drawing

$assetDir = Join-Path $PSScriptRoot '..\food_machine_app\assets\demo'
New-Item -ItemType Directory -Path $assetDir -Force | Out-Null

function Get-Color([string]$hex) {
    [System.Drawing.ColorTranslator]::FromHtml($hex)
}

function Fill-Ellipse($graphics, [string]$hex, [double]$x, [double]$y, [double]$w, [double]$h) {
    $brush = [System.Drawing.SolidBrush]::new((Get-Color $hex))
    $graphics.FillEllipse($brush, [single]$x, [single]$y, [single]$w, [single]$h)
    $brush.Dispose()
}

function Draw-Ellipse($graphics, [string]$hex, [single]$width, [double]$x, [double]$y, [double]$w, [double]$h) {
    $pen = [System.Drawing.Pen]::new((Get-Color $hex), $width)
    $graphics.DrawEllipse($pen, [single]$x, [single]$y, [single]$w, [single]$h)
    $pen.Dispose()
}

function Draw-Line($graphics, [string]$hex, [single]$width, [double]$x1, [double]$y1, [double]$x2, [double]$y2) {
    $pen = [System.Drawing.Pen]::new((Get-Color $hex), $width)
    $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $graphics.DrawLine($pen, [single]$x1, [single]$y1, [single]$x2, [single]$y2)
    $pen.Dispose()
}

function New-Canvas([string]$start, [string]$end) {
    $bitmap = [System.Drawing.Bitmap]::new(720, 450)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $rect = [System.Drawing.Rectangle]::new(0, 0, 720, 450)
    $gradient = [System.Drawing.Drawing2D.LinearGradientBrush]::new($rect, (Get-Color $start), (Get-Color $end), 25)
    $graphics.FillRectangle($gradient, $rect)
    $gradient.Dispose()
    Fill-Ellipse $graphics '#d7cfc2' 158 36 406 406
    Fill-Ellipse $graphics '#fffdf8' 146 24 406 406
    Draw-Ellipse $graphics '#e9e0d4' 5 158 36 382 382
    Fill-Ellipse $graphics '#f8f4ec' 169 47 360 360
    return @($bitmap, $graphics)
}

function Save-Canvas($bitmap, $graphics, [string]$fileName) {
    $labelBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(230, 255, 255, 255))
    $graphics.FillRectangle($labelBrush, [System.Drawing.RectangleF]::new(28, 28, 158, 38))
    $labelBrush.Dispose()
    $font = [System.Drawing.Font]::new('Segoe UI', 15, [System.Drawing.FontStyle]::Bold)
    $textBrush = [System.Drawing.SolidBrush]::new((Get-Color '#28564e'))
    $graphics.DrawString('DEMO ONLY', $font, $textBrush, 43, 35)
    $textBrush.Dispose()
    $font.Dispose()
    $path = Join-Path $assetDir $fileName
    $bitmap.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $graphics.Dispose()
    $bitmap.Dispose()
    Write-Output "Generated $path"
}

# Saffron rice bowl
$pair = New-Canvas '#f5c28d' '#f7e8ce'; $bitmap, $g = $pair
Fill-Ellipse $g '#f3eddf' 206 105 280 270
$random = [System.Random]::new(42)
for ($i = 0; $i -lt 165; $i++) {
    $x = 225 + $random.Next(240); $y = 126 + $random.Next(220)
    Draw-Line $g '#e2c878' 3 $x $y ($x + $random.Next(8, 18)) ($y + $random.Next(-3, 4))
}
foreach ($point in @(@(270,180),@(365,235),@(315,295),@(405,160),@(265,275),@(370,135),@(300,235),@(425,280))) { Fill-Ellipse $g '#54a36a' $point[0] $point[1] 18 18 }
foreach ($point in @(@(335,175),@(390,300),@(285,225),@(435,220),@(350,320))) { Fill-Ellipse $g '#de744e' $point[0] $point[1] 19 15 }
Draw-Line $g '#cf9c35' 4 300 150 318 135; Draw-Line $g '#cf9c35' 4 340 285 360 270
Save-Canvas $bitmap $g 'saffron_rice.png'

# Garden herb noodles
$pair = New-Canvas '#9dc5ad' '#e5e3be'; $bitmap, $g = $pair
Fill-Ellipse $g '#51423b' 202 100 290 280
Fill-Ellipse $g '#f2d49f' 220 118 254 244
for ($i = 0; $i -lt 8; $i++) {
    $y = 165 + ($i * 22)
    Draw-Line $g '#d28a42' 8 250 $y 440 ($y + 22)
    Draw-Line $g '#f0bd69' 3 252 ($y - 5) 438 ($y + 17)
}
foreach ($point in @(@(275,180),@(345,220),@(390,165),@(315,275),@(420,270),@(265,240),@(370,295))) { Fill-Ellipse $g '#54875a' $point[0] $point[1] 24 12 }
foreach ($point in @(@(292,146),@(405,200),@(350,320),@(435,245))) { Fill-Ellipse $g '#d65e49' $point[0] $point[1] 26 14 }
Fill-Ellipse $g '#fff0d4' 322 196 17 17; Fill-Ellipse $g '#fff0d4' 365 258 16 16
Save-Canvas $bitmap $g 'garden_noodles.png'

# Berry pancakes
$pair = New-Canvas '#e9b5a7' '#f6dfbf'; $bitmap, $g = $pair
Fill-Ellipse $g '#edcda8' 220 95 260 300
Fill-Ellipse $g '#cf9566' 260 145 185 180
Fill-Ellipse $g '#e0ac72' 257 132 192 180
Fill-Ellipse $g '#cf9566' 275 168 165 152
Fill-Ellipse $g '#e0ac72' 272 155 172 151
Fill-Ellipse $g '#cf9566' 285 189 138 118
Fill-Ellipse $g '#e9bd80' 282 176 145 116
Fill-Ellipse $g '#fff3d6' 325 215 46 35
foreach ($point in @(@(265,165),@(388,170),@(286,280),@(405,270),@(350,140))) { Fill-Ellipse $g '#35466e' $point[0] $point[1] 25 23; Fill-Ellipse $g '#7189bd' ($point[0]+5) ($point[1]+4) 5 5 }
foreach ($point in @(@(300,225),@(385,230),@(348,300))) { Fill-Ellipse $g '#d95357' $point[0] $point[1] 24 25; Draw-Line $g '#ffe7c5' 3 ($point[0]+8) ($point[1]+5) ($point[0]+17) ($point[1]+17) }
Save-Canvas $bitmap $g 'berry_pancakes.png'

# Tomato soup and toast
$pair = New-Canvas '#ebac75' '#f4dfbb'; $bitmap, $g = $pair
Fill-Ellipse $g '#d7c9b3' 204 100 290 280
Fill-Ellipse $g '#fffaf0' 198 96 290 280
Fill-Ellipse $g '#cc6048' 224 122 238 228
Fill-Ellipse $g '#f7d5bb' 283 162 138 134
Draw-Ellipse $g '#f7d5bb' 10 282 161 140 136
Fill-Ellipse $g '#f7d5bb' 333 210 37 37
foreach ($point in @(@(270,185),@(389,260),@(348,300),@(416,195))) { Fill-Ellipse $g '#4b7d51' $point[0] $point[1] 14 11 }
Fill-Ellipse $g '#d8aa6d' 465 320 105 54
Fill-Ellipse $g '#f4d09b' 472 316 96 45
Draw-Line $g '#f2e1bd' 5 495 326 545 350
Save-Canvas $bitmap $g 'tomato_soup.png'
