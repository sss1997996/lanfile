import Foundation

/// 电脑浏览器看到的那个页面，纯内联 HTML/CSS/JS。
enum WebPage {

    static func message(title: String, message: String) -> String {
        """
        <!doctype html><html lang="zh-CN"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width,initial-scale=1">
        <title>\(title)</title>
        <style>
        body{margin:0;font-family:-apple-system,"Segoe UI","PingFang SC",sans-serif;background:#f5f6f8;
        display:flex;min-height:100vh;align-items:center;justify-content:center;color:#1c1c1e}
        .card{background:#fff;border-radius:18px;padding:32px 28px;box-shadow:0 12px 40px rgba(0,0,0,.08);text-align:center;max-width:420px}
        h1{font-size:20px;margin:0 0 8px}p{color:#6b7280;margin:0 0 20px}
        a{display:inline-block;background:#0a84ff;color:#fff;text-decoration:none;padding:10px 20px;border-radius:10px;font-size:14px}
        </style></head><body><div class="card"><h1>\(title)</h1><p>\(message)</p>
        <a href="/">返回文件列表</a></div></body></html>
        """
    }

    static func index(deviceName: String) -> String {
        """
        <!doctype html><html lang="zh-CN"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width,initial-scale=1">
        <title>\(deviceName) · 局域网文件</title>
        <style>
        *{box-sizing:border-box}
        body{margin:0;font-family:-apple-system,"Segoe UI","PingFang SC",sans-serif;background:#f5f6f8;color:#1c1c1e}
        header{background:#fff;border-bottom:1px solid #e5e7eb;padding:16px 24px;display:flex;align-items:center;gap:14px;position:sticky;top:0;z-index:5}
        .logo{width:38px;height:38px;border-radius:10px;background:linear-gradient(135deg,#0a84ff,#5e5ce6);display:flex;align-items:center;justify-content:center;color:#fff;font-size:18px}
        .title{font-size:16px;font-weight:600}
        .sub{font-size:12px;color:#8e8e93}
        .spacer{flex:1}
        button,.btn{border:none;background:#0a84ff;color:#fff;padding:9px 16px;border-radius:10px;font-size:13px;cursor:pointer}
        button.ghost{background:#eef2f7;color:#1c1c1e}
        main{max-width:960px;margin:0 auto;padding:20px 24px 60px}
        .crumbs{font-size:13px;color:#6b7280;margin-bottom:14px;word-break:break-all}
        .crumbs a{color:#0a84ff;text-decoration:none}
        .panel{background:#fff;border-radius:16px;box-shadow:0 6px 24px rgba(0,0,0,.05);overflow:hidden}
        .row{display:flex;align-items:center;gap:12px;padding:12px 18px;border-bottom:1px solid #f1f2f4}
        .row:last-child{border-bottom:none}
        .row:hover{background:#fafbfc}
        .ico{font-size:20px;width:26px;text-align:center}
        .name{flex:1;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;font-size:14px}
        .meta{font-size:12px;color:#8e8e93;white-space:nowrap}
        .hint{text-align:center;color:#8e8e93;font-size:13px;padding:40px 0}
        .drop{margin-top:16px;border:2px dashed #d5d9e0;border-radius:16px;padding:22px;text-align:center;color:#8e8e93;font-size:13px;transition:.2s}
        .drop.on{border-color:#0a84ff;background:#f0f7ff;color:#0a84ff}
        .status{font-size:12px;color:#0a84ff;margin-top:10px;min-height:16px}
        </style></head>
        <body>
        <header>
          <div class="logo">▤</div>
          <div><div class="title">\(deviceName)</div><div class="sub" id="origin"></div></div>
          <div class="spacer"></div>
          <button class="ghost" onclick="newFolder()">新建文件夹</button>
          <button onclick="document.getElementById('picker').click()">上传文件</button>
          <input id="picker" type="file" multiple style="display:none" onchange="pick(this)">
        </header>
        <main>
          <div class="crumbs" id="crumbs"></div>
          <div class="panel" id="list"><div class="hint">读取中…</div></div>
          <div class="drop" id="drop">把文件拖到这里，或点右上角「上传文件」</div>
          <div class="status" id="status"></div>
        </main>
        <script>
        var current = "";
        var ICONS = {jpg:"🖼",jpeg:"🖼",png:"🖼",gif:"🖼",heic:"🖼",webp:"🖼",bmp:"🖼",tiff:"🖼",
          mp4:"🎬",mov:"🎬",m4v:"🎬",avi:"🎬",mkv:"🎬",
          mp3:"🎵",m4a:"🎵",wav:"🎵",flac:"🎵",
          pdf:"📕",zip:"📦",rar:"📦","7z":"📦",ipa:"📦",apk:"📦",
          doc:"📄",docx:"📄",xls:"📊",xlsx:"📊",csv:"📊",ppt:"📽",pptx:"📽",
          txt:"📝",md:"📝",json:"📝",html:"📝",swift:"📝",py:"📝"};

        document.getElementById("origin").textContent = location.host;

        function icon(it){
          if(it.dir) return "📁";
          var ext = (it.name.split(".").pop() || "").toLowerCase();
          return ICONS[ext] || "📄";
        }

        function crumbs(path){
          var box = document.getElementById("crumbs");
          var parts = path ? path.split("/") : [];
          var html = '<a href="#" onclick="load(\\'\\');return false;">根目录</a>';
          var acc = "";
          for (var i = 0; i < parts.length; i++){
            acc = acc ? acc + "/" + parts[i] : parts[i];
                       html += ' / <a href="#" onclick="load(decodeURIComponent(\\'' + encodeURIComponent(acc) + '\\''));return false;">' + parts[i] + '</a>';
          box.innerHTML = html;
        }

        function load(path){
          fetch("/api/list?path=" + encodeURIComponent(path)).then(function(r){return r.json()}).then(function(data){
            if(data.error){ document.getElementById("list").innerHTML = '<div class="hint">' + data.error + '</div>'; return; }
            current = data.path || "";
            crumbs(current);
            var items = data.items || [];
            if(items.length === 0){ document.getElementById("list").innerHTML = '<div class="hint">这个文件夹是空的</div>'; return; }
            var html = "";
            for(var i = 0; i < items.length; i++){
              var it = items[i];
              var act = it.dir
                ? 'onclick="load(decodeURIComponent(\\'' + encodeURIComponent(it.path) + '\\'))" style="cursor:pointer"'
                : "";
              html += '<div class="row" ' + act + '>';
              html += '<div class="ico">' + icon(it) + '</div>';
              html += '<div class="name">' + it.name + '</div>';
              html += '<div class="meta">' + (it.dir ? "文件夹" : it.sizeText) + '</div>';
              html += '<div class="meta">' + it.date + '</div>';
              if(!it.dir){
                html += '<a class="btn" href="/download?path=' + encodeURIComponent(it.path) + '">下载</a>';
              }
              html += '</div>';
            }
            document.getElementById("list").innerHTML = html;
          });
        }

        function status(text){ document.getElementById("status").textContent = text; }

        function uploadFiles(files){
          if(!files || files.length === 0) return;
          var form = new FormData();
          for(var i = 0; i < files.length; i++){ form.append("files", files[i], files[i].name); }
          status("正在上传 " + files.length + " 个文件…");
          fetch("/upload?path=" + encodeURIComponent(current), {method:"POST", body:form})
            .then(function(){ status("上传完成"); load(current); })
            .catch(function(){ status("上传失败，检查网络后重试"); });
        }

        function pick(input){ uploadFiles(input.files); input.value = ""; }

        function newFolder(){
          var name = prompt("新文件夹名称");
          if(!name) return;
          fetch("/api/mkdir?path=" + encodeURIComponent(current) + "&name=" + encodeURIComponent(name), {method:"POST"})
            .then(function(){ load(current); });
        }

        var drop = document.getElementById("drop");
        drop.addEventListener("dragover", function(e){ e.preventDefault(); drop.classList.add("on"); });
        drop.addEventListener("dragleave", function(){ drop.classList.remove("on"); });
        drop.addEventListener("drop", function(e){
          e.preventDefault(); drop.classList.remove("on");
          uploadFiles(e.dataTransfer.files);
        });

        load("");
        </script>
        </body></html>
        """
    }
}
