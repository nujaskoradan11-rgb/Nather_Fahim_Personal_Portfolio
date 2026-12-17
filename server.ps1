param(
    [int]$port = 3001
)
$root = $PSScriptRoot

Add-Type -TypeDefinition @"
using System;
using System.IO;
using System.Net;
using System.Threading;

public class LocalWebServer {
    private HttpListener _listener;
    private string _root;
    private volatile bool _running;

    public void Start(int port, string root) {
        _root = Path.GetFullPath(root);
        _listener = new HttpListener();
        _listener.Prefixes.Add("http://localhost:" + port + "/");
        _listener.Prefixes.Add("http://127.0.0.1:" + port + "/");
        _listener.Start();
        _running = true;

        new Thread(() => {
            while (_running) {
                try {
                    var context = _listener.GetContext();
                    ThreadPool.QueueUserWorkItem(ctx => ProcessRequest((HttpListenerContext)ctx), context);
                } catch {
                    if (!_running) break;
                }
            }
        }) { IsBackground = true }.Start();
    }

    private void ProcessRequest(HttpListenerContext ctx) {
        try {
            string rawPath = ctx.Request.Url.LocalPath.TrimStart('/');
            if (string.IsNullOrEmpty(rawPath)) rawPath = "index.html";
            string filePath = Path.Combine(_root, rawPath.Replace('/', Path.DirectorySeparatorChar));

            if (File.Exists(filePath)) {
                string ext = Path.GetExtension(filePath).ToLowerInvariant();
                string contentType = "application/octet-stream";
                switch (ext) {
                    case ".html": contentType = "text/html; charset=utf-8"; break;
                    case ".css": contentType = "text/css; charset=utf-8"; break;
                    case ".js": contentType = "application/javascript; charset=utf-8"; break;
                    case ".jpg":
                    case ".jpeg": contentType = "image/jpeg"; break;
                    case ".png": contentType = "image/png"; break;
                    case ".svg": contentType = "image/svg+xml"; break;
                    case ".ico": contentType = "image/x-icon"; break;
                    case ".json": contentType = "application/json; charset=utf-8"; break;
                }
                ctx.Response.ContentType = contentType;
                ctx.Response.Headers.Add("Access-Control-Allow-Origin", "*");
                if (ext == ".jpg" || ext == ".png") {
                    ctx.Response.Headers.Add("Cache-Control", "public, max-age=86400");
                }
                using (var fs = File.OpenRead(filePath)) {
                    ctx.Response.ContentLength64 = fs.Length;
                    fs.CopyTo(ctx.Response.OutputStream);
                }
                ctx.Response.StatusCode = 200;
            } else {
                ctx.Response.StatusCode = 404;
                byte[] notFound = System.Text.Encoding.UTF8.GetBytes("File Not Found");
                ctx.Response.ContentLength64 = notFound.Length;
                ctx.Response.OutputStream.Write(notFound, 0, notFound.Length);
            }
        } catch {
        } finally {
            try { ctx.Response.Close(); } catch {}
        }
    }

    public void Stop() {
        _running = false;
        try { _listener.Stop(); } catch {}
        try { _listener.Close(); } catch {}
    }
}
"@

$server = New-Object LocalWebServer
$server.Start($port, $root)

Write-Host "=========================================="
Write-Host "  Smooth Scroll Animation Server Running  "
Write-Host "  URL: http://localhost:$port"
Write-Host "=========================================="

try {
    while ($true) {
        Start-Sleep -Seconds 1
    }
} finally {
    $server.Stop()
}
