<#
.SYNOPSIS
    Executa OCR em lote usando o motor nativo do Windows 10/11 (Windows.Media.Ocr.OcrEngine).
.DESCRIPTION
    Lê um manifesto JSON com pares { image_path, out_path }, executa OCR em português (pt-BR)
    nativamente via WinRT (sem precisar instalar Tesseract) e salva os textos em UTF-8.
#>

param(
    [Parameter(Mandatory = $true)]
    [string]$ManifestPath,

    [string]$LanguageTag = "pt-BR"
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

Add-Type -AssemblyName System.Runtime.WindowsRuntime
[Windows.Graphics.Imaging.BitmapDecoder, Windows.Graphics.Imaging, ContentType = WindowsRuntime] | Out-Null
[Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType = WindowsRuntime] | Out-Null
[Windows.Globalization.Language, Windows.Globalization, ContentType = WindowsRuntime] | Out-Null

$asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
})[0]

function Await($WinRtTask, $ResultType) {
    $asTask = $asTaskGeneric.MakeGenericMethod($ResultType)
    $netTask = $asTask.Invoke($null, @($WinRtTask))
    $netTask.Wait(-1) | Out-Null
    $netTask.Result
}

$lang = [Windows.Globalization.Language]::new($LanguageTag)
$ocrEngine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromLanguage($lang)
if ($null -eq $ocrEngine) {
    $ocrEngine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
}
if ($null -eq $ocrEngine) {
    throw "Nenhum pacote de idioma OCR disponivel no Windows. Instale pt-BR em Configuracoes > Hora e idioma > Idioma."
}

$jsonText = [System.IO.File]::ReadAllText($ManifestPath, [System.Text.Encoding]::UTF8)
$parsed = ConvertFrom-Json -InputObject $jsonText
$items = @($parsed)

$count = 0
$total = $items.Count
foreach ($item in $items) {
    $count++
    $imgPath = $item.image_path
    $outPath = $item.out_path
    try {
        $fs = [System.IO.File]::OpenRead($imgPath)
        $ras = [System.IO.WindowsRuntimeStreamExtensions]::AsRandomAccessStream($fs)
        $decoder = Await ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($ras)) ([Windows.Graphics.Imaging.BitmapDecoder])
        $bitmap = Await ($decoder.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
        $ocrResult = Await ($ocrEngine.RecognizeAsync($bitmap)) ([Windows.Media.Ocr.OcrResult])

        $lines = @()
        foreach ($line in $ocrResult.Lines) {
            $lines += $line.Text
        }
        $textOut = ($lines -join "`n")

        $dir = [System.IO.Path]::GetDirectoryName($outPath)
        if (-not [System.IO.Directory]::Exists($dir)) {
            [System.IO.Directory]::CreateDirectory($dir) | Out-Null
        }
        [System.IO.File]::WriteAllText($outPath, $textOut, (New-Object System.Text.UTF8Encoding($false)))

        $bitmap.Dispose()
        $ras.Dispose()
        $fs.Dispose()
    }
    catch {
        Write-Warning "Falha no OCR de $imgPath : $_"
    }

    if ($count % 25 -eq 0 -or $count -eq $total) {
        Write-Output "OCR progresso: $count / $total"
    }
}
