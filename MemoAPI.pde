/**
 * ============================================================
 *  MemoAPI.pde ― メモ機能の「データの保存と読み込み」だけのタブ（見た目は MemoScreen.pde）
 * ============================================================
 *  ・Supabase は使いません。メモはこのスマホの中にファイルとして保存されます
 *  ・保存場所：【Android】アプリ専用のフォルダ（getFilesDir）\bangapp\memo\ログインしたユーザーのID\
 *        memos.json … テキストとフォルダの一覧（名前・タグ・カラー・本文）
 *        files\     … 挿入したファイル
 *    （スケッチフォルダには置かないので、フォルダを人に渡してもメモは一緒に渡りません。
 *      ログインするユーザーが違えば、別のメモになります）
 *  ・別のスマホ・パソコンでは同じメモは見られません（PC 版のメモとも別です）
 *  ・アプリをアンインストールすると、メモも消えます
 *  ・保存は裏側（別スレッド）で行うので、画面は止まりません
 *
 *  よく使うもの:
 *    memo.load()                      メモを読み込む（メモ画面を開いたとき）
 *    memo.childrenOf(フォルダID)       フォルダの中身（一番上は null）
 *    memo.create(下書き, 親ID)         テキスト／フォルダを作る（名前・タグ・カラーは下書きに入れておく）
 *    memo.save(item)                  名前・タグ・カラー・本文を保存
 *    memo.delete(item)                削除（フォルダなら中身ごと）
 *    memo.insertUri(item, uri)        ファイルを挿入（【Android】ファイル選択で選んだもの）
 *    memo.removeBlock(item, block)    挿入したファイルを取り除く
 * ============================================================
 */

MemoService memo = new MemoService();

final int    MEMO_MAX_FOLDER_DEPTH = 3;                 // フォルダは 3 重まで
final long   MEMO_MAX_FILE_BYTES   = 10L * 1024 * 1024; // 挿入できるファイルは 10MB まで
final String MEMO_DEFAULT_COLOR    = "#4BAF7D";
final String[] MEMO_COLORS      = {"#B04A4A", "#B09A4A", "#4BAF7D", "#4A8CB0", "#5A4AB0", "#B04AB0", "#7A7A7A"};
final String[] MEMO_COLOR_NAMES = {"赤", "黄", "緑", "青", "紫", "ピンク", "グレー"};

// ---------- 本文の 1 かたまり（文章 or 挿入したファイル） ----------
class MemoBlock {
  String type = "text";            // "text" = 文章 / "file" = 挿入したファイル
  String text = "";
  String path = "", name = "", mime = "";   // path は files フォルダの中のファイル名
  long size = 0;
  // ↓ 表示用（保存はしない）
  volatile PImage img = null;      // 表示サイズに縮めた画像
  volatile PImage full = null;     // 元の大きさの画像（クリックで拡大表示）
  volatile boolean imgLoading = false, imgFailed = false;

  boolean isText()  { return type.equals("text"); }
  boolean isImage() { return !isText() && mime.startsWith("image/"); }

  JSONObject toJSON() {
    JSONObject o = new JSONObject();
    o.setString("type", type);
    if (isText()) {
      o.setString("text", text);
    } else {
      o.setString("path", path);
      o.setString("name", name);
      o.setString("mime", mime);
      o.setLong("size", size);
    }
    return o;
  }
}

MemoBlock memoTextBlock(String t) {
  MemoBlock b = new MemoBlock();
  b.text = t;
  return b;
}

MemoBlock memoBlockFromJSON(JSONObject o) {
  MemoBlock b = new MemoBlock();
  b.type = o.getString("type", "text");
  b.text = o.getString("text", "");
  b.path = o.getString("path", "");
  b.name = o.getString("name", "");
  b.mime = o.getString("mime", "");
  b.size = o.getLong("size", 0);
  return b;
}

// ---------- テキスト or フォルダ ----------
class MemoItem {
  String id = "", parentId = null;
  String kind = "text";                  // "text" or "folder"
  String title = "";
  String colorHex = MEMO_DEFAULT_COLOR;
  volatile ArrayList<String> tags = new ArrayList<String>();
  volatile ArrayList<MemoBlock> content = new ArrayList<MemoBlock>();   // 書き換えるときは新しいリストに差し替える
  String createdAt = "", updatedAt = "";

  boolean isFolder() { return kind.equals("folder"); }
  color col() { return hexColor(colorHex); }
  String displayTitle() { return title.length() > 0 ? title : (isFolder() ? "無題のフォルダ" : "無題のテキスト"); }
  String tagLine() { return join(tags.toArray(new String[0]), ", "); }

  String plainText() {
    StringBuilder sb = new StringBuilder();
    for (MemoBlock b : content) if (b.isText()) sb.append(b.text).append("\n");
    return sb.toString();
  }

  long createdMillis() { return memoParseTime(createdAt); }
  long updatedMillis() { return memoParseTime(updatedAt); }

  JSONObject toJSON() {
    JSONObject o = new JSONObject();
    o.setString("id", id);
    if (parentId != null) o.setString("parent_id", parentId);
    o.setString("kind", kind);
    o.setString("title", title);
    o.setString("color", colorHex);
    o.setJSONArray("tags", memoTagsJSON(tags));
    o.setJSONArray("content", memoContentJSON(content));
    o.setString("created_at", createdAt);
    o.setString("updated_at", updatedAt);
    return o;
  }
}

MemoItem memoItemFromJSON(JSONObject o) {
  MemoItem it = new MemoItem();
  it.id = o.getString("id", "");
  it.parentId = (o.hasKey("parent_id") && !o.isNull("parent_id")) ? o.getString("parent_id") : null;
  it.kind = o.getString("kind", "text");
  it.title = o.getString("title", "");
  it.colorHex = o.getString("color", MEMO_DEFAULT_COLOR);
  it.createdAt = o.getString("created_at", "");
  it.updatedAt = o.getString("updated_at", "");
  ArrayList<String> tags = new ArrayList<String>();
  if (o.hasKey("tags") && !o.isNull("tags")) {
    JSONArray t = o.getJSONArray("tags");
    for (int i = 0; i < t.size(); i++) tags.add(t.getString(i));
  }
  it.tags = tags;
  ArrayList<MemoBlock> content = new ArrayList<MemoBlock>();
  if (o.hasKey("content") && !o.isNull("content")) {
    JSONArray c = o.getJSONArray("content");
    for (int i = 0; i < c.size(); i++) content.add(memoBlockFromJSON(c.getJSONObject(i)));
  }
  it.content = content;
  return it;
}

JSONArray memoTagsJSON(ArrayList<String> tags) {
  JSONArray a = new JSONArray();
  for (String t : tags) a.append(t);
  return a;
}

JSONArray memoContentJSON(ArrayList<MemoBlock> content) {
  JSONArray a = new JSONArray();
  for (MemoBlock b : content) a.append(b.toJSON());
  return a;
}

// 「旅行, 写真、あとで」→ ["旅行", "写真", "あとで"]
ArrayList<String> memoParseTags(String s) {
  ArrayList<String> out = new ArrayList<String>();
  if (s == null) return out;
  for (String p : s.split("[,、，]")) {
    String t = p.trim();
    if (t.length() > 0 && !out.contains(t) && out.size() < 10) out.add(t);
  }
  return out;
}

int memoColorIndex(String hex) {
  for (int i = 0; i < MEMO_COLORS.length; i++) if (MEMO_COLORS[i].equalsIgnoreCase(hex)) return i;
  return -1;
}

// 【Android】java.time の代わりに、メインタブの isoNow / isoToMillis を使う
String memoNow() { return isoNow(); }

long memoParseTime(String s) { return isoToMillis(s); }

// ============================================================
//  本体
// ============================================================
class MemoService {
  // ---- 状態（読むだけにしてください） ----
  volatile boolean loading = false, loaded = false;
  final java.util.concurrent.atomic.AtomicInteger busyCount = new java.util.concurrent.atomic.AtomicInteger();   // 保存などの最中なら 1 以上
  volatile String lastError = "";                   // 読み込みのエラー
  volatile String status = "";                      // 画面下に出すお知らせ
  volatile int statusAt = -100000;
  volatile int version = 0;                         // 中身が変わるたびに +1
  volatile MemoItem created = null;                 // いま作ったもの（画面側で開く）

  private final Object lock = new Object();         // 一覧とファイルの読み書きは 1 つずつ
  private ArrayList<MemoItem> items = new ArrayList<MemoItem>();
  private java.io.File dir = null;                  // このユーザーのメモの保存場所

  boolean busy() { return busyCount.get() > 0; }
  void say(String s) { status = s; statusAt = millis(); }

  MemoItem takeCreated() { MemoItem c = created; created = null; return c; }

  // 保存場所：【Android】アプリ専用のフォルダ\bangapp\memo\ユーザーID（ログインしていなければ local）
  java.io.File userDir() {
    String who = (myId != null && myId.length() > 0) ? myId : "local";
    who = who.replaceAll("[^0-9A-Za-z_-]", "_");
    return new java.io.File(getActivity().getFilesDir(),
      "bangapp" + java.io.File.separator + "memo" + java.io.File.separator + who);
  }
  java.io.File listFile()  { return new java.io.File(dir, "memos.json"); }
  java.io.File filesDir()  { return new java.io.File(dir, "files"); }
  java.io.File fileOf(MemoBlock b) { return new java.io.File(filesDir(), b.path); }

  // ================= 読む =================

  /** フォルダの中身（一番上は null） */
  ArrayList<MemoItem> childrenOf(String parentId) {
    ArrayList<MemoItem> out = new ArrayList<MemoItem>();
    synchronized (lock) {
      for (MemoItem it : items) {
        if (parentId == null ? it.parentId == null : parentId.equals(it.parentId)) out.add(it);
      }
    }
    return out;
  }

  int childCount(String id) { return childrenOf(id).size(); }

  /** ログアウトのときに呼ぶ（次の人に前の人のメモが見えないように） */
  void reset() {
    synchronized (lock) { items = new ArrayList<MemoItem>(); dir = null; }
    loaded = false;
    lastError = "";
    created = null;
  }

  /** メモを読み込む（ファイルがなければ空から始める） */
  void load() {
    if (loading) return;
    loading = true;
    runAsync(new Runnable() { public void run() {
      try {
        synchronized (lock) {
          dir = userDir();
          filesDir().mkdirs();
          ArrayList<MemoItem> list = new ArrayList<MemoItem>();
          java.io.File f = listFile();
          if (f.exists()) {
            JSONObject root = parseJSONObject(readTextFile(f));
            JSONArray a = root.getJSONArray("items");
            for (int i = 0; i < a.size(); i++) list.add(memoItemFromJSON(a.getJSONObject(i)));
          }
          items = list;
        }
        lastError = "";
        loaded = true;
        version++;
      } catch (Exception e) {
        lastError = "メモを読み込めませんでした（memos.json が壊れているかもしれません）";
      } finally {
        loading = false;
      }
    }});
  }

  // 一覧をファイルに書き出す（いったん別名で書いてから置き換えるので、途中で落ちても壊れにくい）
  // ※ lock の中から呼ぶ
  private boolean writeList() {
    try {
      JSONArray a = new JSONArray();
      for (MemoItem it : items) a.append(it.toJSON());
      JSONObject root = new JSONObject();
      root.setInt("version", 1);
      root.setJSONArray("items", a);
      java.io.File tmp = new java.io.File(dir, "memos.json.tmp");
      if (!writeTextFile(tmp, root.toString())) throw new RuntimeException("書き込めません");
      // 【Android】java.nio.file の代わりに renameTo（同じフォルダの中なら、置き換えも一瞬で終わる）
      if (!tmp.renameTo(listFile())) {
        listFile().delete();
        if (!tmp.renameTo(listFile())) throw new RuntimeException("置き換えられません");
      }
      version++;
      return true;
    } catch (Exception e) {
      say("保存できませんでした（" + e.getMessage() + "）");
      return false;
    }
  }

  // ================= 作る・保存・削除 =================

  /** テキストかフォルダを作る。draft に種類（kind）・名前・タグ・カラーを入れて渡す。parentId は入れるフォルダ（一番上は null） */
  void create(final MemoItem draft, final String parentId) {
    work(new Runnable() { public void run() {
      synchronized (lock) {
        if (dir == null) return;
        if (draft.isFolder() && folderDepth(parentId) >= MEMO_MAX_FOLDER_DEPTH) { say("フォルダは3重までです"); return; }
        MemoItem n = new MemoItem();
        n.id = java.util.UUID.randomUUID().toString();
        n.parentId = parentId;
        n.kind = draft.kind;
        n.title = draft.title;
        n.tags = new ArrayList<String>(draft.tags);
        n.colorHex = draft.colorHex;
        n.createdAt = n.updatedAt = memoNow();
        items.add(n);
        if (writeList()) created = n;
        else items.remove(n);
      }
    }});
  }

  // フォルダの深さ（一番上 = 0、一番上にあるフォルダの中 = 1 …）
  private int folderDepth(String folderId) {
    int d = 0;
    String cur = folderId;
    while (cur != null && d < 10) {
      d++;
      String next = null;
      for (MemoItem it : items) if (it.id.equals(cur)) { next = it.parentId; break; }
      cur = next;
    }
    return d;
  }

  /** 名前・タグ・カラー・本文を保存 */
  void save(final MemoItem it) {
    work(new Runnable() { public void run() {
      synchronized (lock) {
        if (dir == null) return;
        it.updatedAt = memoNow();
        writeList();
      }
    }});
  }

  /** 削除（フォルダなら中身ごと。挿入したファイルも消す） */
  void delete(final MemoItem it) {
    work(new Runnable() { public void run() {
      synchronized (lock) {
        if (dir == null) return;
        ArrayList<MemoItem> all = new ArrayList<MemoItem>();
        collect(it, all);
        items.removeAll(all);
        if (!writeList()) { items.addAll(all); return; }
        for (MemoItem m : all) {
          for (MemoBlock b : m.content) if (!b.isText()) fileOf(b).delete();
        }
      }
      say("削除しました");
    }});
  }

  private void collect(MemoItem it, ArrayList<MemoItem> out) {
    out.add(it);
    for (MemoItem k : items) if (it.id.equals(k.parentId)) collect(k, out);
  }

  // ================= ファイル =================

  /** ファイルを本文の最後に挿入して保存する（メモ用のフォルダにコピーしておく）
   *  【Android】ファイル選択（androidPickFile）で選んだ uri を渡す */
  void insertUri(final MemoItem it, final android.net.Uri uri) {
    work(new Runnable() { public void run() {
      android.content.ContentResolver cr = getActivity().getContentResolver();
      // ファイル名と大きさを調べる
      String name = "file";
      long size = -1;
      android.database.Cursor c = null;
      try {
        c = cr.query(uri, null, null, null, null);
        if (c != null && c.moveToFirst()) {
          int ni = c.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME);
          int si = c.getColumnIndex(android.provider.OpenableColumns.SIZE);
          if (ni >= 0 && c.getString(ni) != null) name = c.getString(ni);
          if (si >= 0 && !c.isNull(si)) size = c.getLong(si);
        }
      } catch (Exception e) {
      } finally {
        if (c != null) c.close();
      }
      if (size > MEMO_MAX_FILE_BYTES) { say("ファイルが大きすぎます（10MB まで）"); return; }
      String mime = cr.getType(uri);
      if (mime == null || mime.length() == 0) mime = memoGuessMime(name);
      synchronized (lock) {
        if (dir == null) return;
        String ext = memoExt(name);
        if (ext.length() == 0) ext = memoExtFromMime(mime);
        String saved = java.util.UUID.randomUUID().toString() + ext;
        java.io.File out = new java.io.File(filesDir(), saved);
        long count = 0;
        java.io.InputStream in = null;
        java.io.OutputStream os = null;
        try {
          filesDir().mkdirs();
          in = cr.openInputStream(uri);
          os = new java.io.FileOutputStream(out);
          byte[] buf = new byte[8192];
          int n;
          while ((n = in.read(buf)) > 0) {
            count += n;
            if (count > MEMO_MAX_FILE_BYTES) break;
            os.write(buf, 0, n);
          }
        } catch (Exception e) {
          count = -1;
        } finally {
          try { if (in != null) in.close(); } catch (Exception e) {}
          try { if (os != null) os.close(); } catch (Exception e) {}
        }
        if (count < 0) { out.delete(); say("ファイルを読み込めませんでした"); return; }
        if (count > MEMO_MAX_FILE_BYTES) { out.delete(); say("ファイルが大きすぎます（10MB まで）"); return; }
        MemoBlock b = new MemoBlock();
        b.type = "file"; b.path = saved; b.name = name; b.mime = mime; b.size = count;
        ArrayList<MemoBlock> list = new ArrayList<MemoBlock>(it.content);
        list.add(b);
        it.content = list;
        it.updatedAt = memoNow();
        if (writeList()) say("「" + name + "」を挿入しました");
      }
    }});
  }

  /** 本文から挿入したファイル（画像など）を取り除いて保存し、保存してあったファイルも消す */
  void removeBlock(final MemoItem it, final MemoBlock b) {
    work(new Runnable() { public void run() {
      synchronized (lock) {
        if (dir == null) return;
        ArrayList<MemoBlock> old = it.content;
        ArrayList<MemoBlock> list = new ArrayList<MemoBlock>(old);
        if (!list.remove(b)) return;
        it.content = list;
        it.updatedAt = memoNow();
        if (!writeList()) { it.content = old; return; }
        if (!b.isText()) fileOf(b).delete();
      }
      say("「" + b.name + "」を削除しました");
    }});
  }

  /** 画像を読み込んで、表示用（maxW × maxH に収めたもの）と元の大きさの 2 つを用意する */
  void loadBlockImage(final MemoBlock b, final float maxW, final float maxH) {
    if (b.img != null || b.imgLoading || b.imgFailed || dir == null) return;
    b.imgLoading = true;
    final java.io.File f = fileOf(b);
    runAsync(new Runnable() { public void run() {
      try {
        PImage full = f.exists() ? loadImageFile(f, 1600) : null;   // 【Android】大きな写真でも落ちないよう、縮めて読む
        if (full == null || full.width <= 0) { b.imgFailed = true; return; }
        PImage disp = full.get();
        float sc = min(1, min(maxW / full.width, maxH / full.height));
        if (sc < 1) disp.resize(max(1, round(full.width * sc)), max(1, round(full.height * sc)));
        b.full = full;
        b.img = disp;
        version++;
      } catch (Exception e) {
        b.imgFailed = true;
      } finally {
        b.imgLoading = false;
      }
    }});
  }

  /** 画像以外のファイルを開く
   *  【Android】ほかのアプリにファイルを渡すには FileProvider の設定が必要なので、いまは未対応 */
  void openFile(final MemoBlock b) {
    if (dir == null) return;
    say("スマホでは、画像以外のファイルはまだ開けません");
  }

  // ================= 内部 =================

  private void runAsync(Runnable r) { new Thread(r).start(); }

  // 保存などの作業（終わるまで busy() が true）
  private void work(final Runnable r) {
    busyCount.incrementAndGet();
    runAsync(new Runnable() { public void run() {
      try { r.run(); }
      catch (Exception e) { say("エラーが起きました（" + e.getMessage() + "）"); }
      finally { busyCount.decrementAndGet(); }
    }});
  }
}

// ---------- ファイルの種類 ----------
String memoExt(String fileName) {
  int dot = fileName.lastIndexOf('.');
  if (dot < 0) return "";
  String e = fileName.substring(dot + 1).toLowerCase();
  return e.matches("[a-z0-9]{1,8}") ? "." + e : "";
}

String memoGuessMime(String name) {
  String e = memoExt(name);
  if (e.equals(".png")) return "image/png";
  if (e.equals(".jpg") || e.equals(".jpeg")) return "image/jpeg";
  if (e.equals(".gif")) return "image/gif";
  if (e.equals(".pdf")) return "application/pdf";
  if (e.equals(".txt")) return "text/plain";
  if (e.equals(".mp3")) return "audio/mpeg";
  if (e.equals(".mp4")) return "video/mp4";
  return "application/octet-stream";
}

String memoSizeText(long n) {
  if (n < 1024) return n + "B";
  if (n < 1024 * 1024) return round(n / 1024.0) + "KB";
  return nf(n / 1024.0 / 1024.0, 0, 1) + "MB";
}

// 【Android】ファイル名に拡張子が無いとき、種類（mime）から決める
String memoExtFromMime(String mime) {
  if (mime == null) return "";
  if (mime.equals("image/png")) return ".png";
  if (mime.equals("image/jpeg")) return ".jpg";
  if (mime.equals("image/gif")) return ".gif";
  if (mime.equals("application/pdf")) return ".pdf";
  if (mime.equals("text/plain")) return ".txt";
  if (mime.equals("audio/mpeg")) return ".mp3";
  if (mime.equals("video/mp4")) return ".mp4";
  return "";
}

// 【Android】画像ファイルを、長いほうの辺が maxSide くらいまでに縮めて読み込む（読めなければ null）
//  スマホの写真は大きいので、そのまま読むとメモリが足りなくなることがある
PImage loadImageFile(java.io.File f, int maxSide) {
  try {
    android.graphics.BitmapFactory.Options o = new android.graphics.BitmapFactory.Options();
    o.inJustDecodeBounds = true;
    android.graphics.BitmapFactory.decodeFile(f.getAbsolutePath(), o);
    if (o.outWidth <= 0 || o.outHeight <= 0) return null;
    int sample = 1;
    while (max(o.outWidth, o.outHeight) / sample > maxSide) sample *= 2;
    android.graphics.BitmapFactory.Options o2 = new android.graphics.BitmapFactory.Options();
    o2.inSampleSize = sample;
    android.graphics.Bitmap bmp = android.graphics.BitmapFactory.decodeFile(f.getAbsolutePath(), o2);
    if (bmp == null) return null;
    int w = bmp.getWidth(), h = bmp.getHeight();
    PImage img = createImage(w, h, ARGB);
    img.loadPixels();
    bmp.getPixels(img.pixels, 0, w, 0, 0, w, h);
    img.updatePixels();
    bmp.recycle();
    return img;
  } catch (Throwable e) {
    return null;
  }
}
