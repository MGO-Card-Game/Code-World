# Draw the five-pip die once at build time, also used in the title bar.
function New-DiceboundIcon([string]$Directory) {
    Add-Type -AssemblyName System.Drawing
    $bitmap = [Drawing.Bitmap]::new(64,64)
    $canvas = [Drawing.Graphics]::FromImage($bitmap)
    $ink = [Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml('#292039'))
    $gold = [Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml('#ffc473'))
    $shadow = [Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml('#c26443'))
    $canvas.FillRectangle($ink, 4, 8, 56, 48)
    $canvas.FillRectangle($ink, 8, 4, 48, 56)
    $canvas.FillRectangle($shadow, 8, 12, 48, 40)
    $canvas.FillRectangle($shadow, 12, 8, 40, 48)
    $canvas.FillRectangle($gold, 8, 12, 48, 34)
    $canvas.FillRectangle($gold, 12, 8, 40, 42)
    foreach ($x in 15, 41) {
        foreach ($y in 12, 37) { $canvas.FillRectangle($ink, $x, $y, 8, 8) }
    }
    $canvas.FillRectangle($ink, 28, 25, 8, 8)
    $canvas.Dispose()
    $bitmap.Save("$Directory/die.png", [Drawing.Imaging.ImageFormat]::Png)
    $bitmap.Dispose()
    $data = [IO.File]::ReadAllBytes("$Directory/die.png")
    $writer = [IO.BinaryWriter]::new([IO.File]::Create("$Directory/die.ico"))
    try {
        $writer.Write([byte[]]@(0,0,1,0,1,0,64,64,0,0,1,0,32,0))
        $writer.Write([int]$data.Length)
        $writer.Write([int]22)
        $writer.Write($data)
    } finally { $writer.Dispose() }
    $ink.Dispose()
    $gold.Dispose()
    $shadow.Dispose()
}
