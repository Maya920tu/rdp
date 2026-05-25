$port = __PORT__
$basePath = "__BASEPATH__"
$htmlFile = "C:\setup\fs.html"
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://+:$port/")
$listener.Start()

while ($listener.IsListening) {
  $ctx = $listener.GetContext()
  $req = $ctx.Request
  $res = $ctx.Response
  $path = $req.Url.LocalPath

  try {
    if ($req.HttpMethod -eq 'GET' -and $path -eq '/') {
      $html = [IO.File]::ReadAllText($htmlFile)
      $buf = [Text.Encoding]::UTF8.GetBytes($html)
      $res.ContentType = 'text/html; charset=utf-8'
      $res.ContentLength64 = $buf.Length
      $res.OutputStream.Write($buf, 0, $buf.Length)
    } elseif ($req.HttpMethod -eq 'GET' -and $path -eq '/files') {
      $items = Get-ChildItem $basePath -Recurse -File | ForEach-Object {
          $rel = $_.FullName.Substring($basePath.Length+1) -replace '\\','/'
          [PSCustomObject]@{ name = $rel; size = $_.Length; date = $_.LastWriteTime.ToString('MM/dd HH:mm') }
      } | ConvertTo-Json
      $buf = [Text.Encoding]::UTF8.GetBytes($items)
      $res.ContentType = 'application/json'
      $res.ContentLength64 = $buf.Length
      $res.OutputStream.Write($buf, 0, $buf.Length)
    } elseif ($req.HttpMethod -eq 'GET' -and $path -like '/download/*') {
      $name = [Uri]::UnescapeDataString($path.Substring(10)).Replace('/','\\')
      $fp = Join-Path $basePath $name
      if (Test-Path $fp) {
        $bytes = [IO.File]::ReadAllBytes($fp)
        $res.ContentType = 'application/octet-stream'
        $res.Headers.Add('Content-Disposition', 'attachment; filename="'+([IO.Path]::GetFileName($fp))+'"')
        $res.ContentLength64 = $bytes.Length
        $res.OutputStream.Write($bytes, 0, $bytes.Length)
      } else { $res.StatusCode = 404; $buf = [Text.Encoding]::UTF8.GetBytes('Not found'); $res.ContentLength64 = $buf.Length; $res.OutputStream.Write($buf,0,$buf.Length) }
    } elseif ($req.HttpMethod -eq 'PUT' -and $path -like '/upload/*') {
      $name = [Uri]::UnescapeDataString($path.Substring(8)).Replace('/','\\')
      $fp = Join-Path $basePath $name
      $dir = Split-Path $fp -Parent
      if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
      $fs = [IO.File]::Open($fp, [IO.FileMode]::Create)
      try { $req.InputStream.CopyTo($fs) } finally { $fs.Close() }
      $buf = [Text.Encoding]::UTF8.GetBytes('OK')
      $res.ContentLength64 = $buf.Length; $res.OutputStream.Write($buf,0,$buf.Length)
    } elseif ($req.HttpMethod -eq 'POST' -and $path -like '/mkdir/*') {
      $name = [Uri]::UnescapeDataString($path.Substring(7)).Replace('/','\\')
      $fp = Join-Path $basePath $name
      New-Item -ItemType Directory -Path $fp -Force | Out-Null
      $buf = [Text.Encoding]::UTF8.GetBytes('OK')
      $res.ContentLength64 = $buf.Length; $res.OutputStream.Write($buf,0,$buf.Length)
    } elseif ($req.HttpMethod -eq 'POST' -and $path -like '/delete/*') {
      $name = [Uri]::UnescapeDataString($path.Substring(8)).Replace('/','\\')
      $fp = Join-Path $basePath $name
      if (Test-Path $fp) { Remove-Item $fp -Force -Recurse }
      $buf = [Text.Encoding]::UTF8.GetBytes('OK')
      $res.ContentLength64 = $buf.Length; $res.OutputStream.Write($buf,0,$buf.Length)
    } elseif ($req.HttpMethod -eq 'POST' -and $path -eq '/delete-multiple') {
      $reader = New-Object IO.StreamReader($req.InputStream)
      $body = $reader.ReadToEnd(); $reader.Close()
      $data = $body | ConvertFrom-Json
      foreach ($n in $data.names) {
        $fp = Join-Path $basePath ($n -replace '/','\\')
        if (Test-Path $fp) { Remove-Item $fp -Force -Recurse }
      }
      $buf = [Text.Encoding]::UTF8.GetBytes('OK')
      $res.ContentLength64 = $buf.Length; $res.OutputStream.Write($buf,0,$buf.Length)
    } elseif ($req.HttpMethod -eq 'POST' -and $path -eq '/rename') {
      $reader = New-Object IO.StreamReader($req.InputStream)
      $body = $reader.ReadToEnd(); $reader.Close()
      $data = $body | ConvertFrom-Json
      $oldFp = Join-Path $basePath ($data.oldName -replace '/','\\')
      $newFp = Join-Path $basePath ($data.newName -replace '/','\\')
      $dir = Split-Path $newFp -Parent
      if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
      if (Test-Path $oldFp) { Rename-Item -Path $oldFp -NewName (Split-Path $newFp -Leaf) -Force }
      $buf = [Text.Encoding]::UTF8.GetBytes('OK')
      $res.ContentLength64 = $buf.Length; $res.OutputStream.Write($buf,0,$buf.Length)
    } else {
      $res.StatusCode = 404; $buf = [Text.Encoding]::UTF8.GetBytes('Not found')
      $res.ContentLength64 = $buf.Length; $res.OutputStream.Write($buf,0,$buf.Length)
    }
  } catch {
    try { $res.StatusCode = 500; $buf = [Text.Encoding]::UTF8.GetBytes('Error: '+$_.Exception.Message); $res.ContentLength64 = $buf.Length; $res.OutputStream.Write($buf,0,$buf.Length) } catch {}
  }
  $res.OutputStream.Close()
}
