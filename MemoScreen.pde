/**
 * ============================================================
 *  MemoScreen.pde ― メモ機能の画面（データと通信は MemoAPI.pde）
 * ============================================================
 *  【Android】クリック → タップ、ホイール → 指でドラッグしてスクロール、ESC → スマホの「戻る」
 *  ・一覧：テキストとフォルダをカードで表示。カードをタップで開く
 *  ・右下の「＋」：テキスト／フォルダを追加（フォルダは 3 重まで）
 *  ・右上の「⋮」：メニュー
 *      テキスト・フォルダを開いているとき … 編集・削除
 *      テキストを開いているとき           … 挿入・チャットへ・AIへ
 *        （チャットへ／AIへ：本文の文章だけを、その入力欄に貼り付ける。送信はしない）
 *      フォルダ（一番上も含む）のとき     … 絞込み・ソート
 *      いつでも                           … 検索
 *  ・メモはこのスマホの中に保存されます（Supabase は使いません。MemoAPI.pde を参照）
 *  ・テキストの本文は、タップすると入力ウィンドウで編集できます（日本語入力が確実）
 * ============================================================
 */

final color MEMO_RED  = #B04A4A;   // 「削除」の色
final color MEMO_MARK = #FFE14D;   // 検索で見つかった文字のマーカー
final color MEMO_TAB  = #D8DDE0;   // フォルダのタブ

// 本文の 1 行（文章の 1 行 or 挿入したファイル）
class MemoRow {
  int block;          // 本文の何番目のかたまりか
  MemoBlock b;
  String line = "";
  boolean file = false;
  int start = 0;      // 上から何行目か
  int span = 1;       // 何行ぶん使うか（画像は数行）
}

class MemoScreen extends Screen {
  // ---- いま開いている場所 ----
  ArrayList<MemoItem> path = new ArrayList<MemoItem>();   // 空 = 一番上

  // ---- 表示の状態 ----
  boolean menuOpen = false, addOpen = false;
  volatile boolean dialogOpen = false;
  volatile boolean pendingBack = false;
  float scroll = 0, maxScroll = 0;
  PImage viewerImg = null;             // 画像を拡大表示しているとき
  float fabAngle = 0;                  // 右下の＋の回転（開くと × までなめらかに回る）

  // ---- 一覧の検索・絞込み・ソート ----
  volatile String listQuery = "";
  volatile String fTag = "";
  volatile int fColor = -1, fDate = 0, fKind = 0;
  volatile int sortMode = 0;
  final String[] SORT_NAMES = {"作成日が新しい順", "作成日が古い順", "変更日が新しい順", "変更日が古い順", "タイトル順（あ→ん）", "タイトル順（ん→あ）"};
  final String[] DATE_NAMES = {"指定なし", "今日", "7日以内", "30日以内", "1年以内"};
  final String[] KIND_NAMES = {"すべて", "テキストだけ", "フォルダだけ"};

  // ---- テキストの検索 ----
  volatile String textQuery = "";
  int matchIndex = 0;
  volatile boolean jumpPending = false;
  ArrayList<Integer> matchRows = new ArrayList<Integer>();

  // ---- クリック判定用 ----
  Rect rBack = new Rect(), rMenuBtn = new Rect(), rFab = new Rect(), rAddText = new Rect(), rAddFolder = new Rect();
  Rect rBannerClose = new Rect(), rPrev = new Rect(), rNext = new Rect();
  ArrayList<Rect> menuRects = new ArrayList<Rect>();
  ArrayList<String> menuIds = new ArrayList<String>();
  ArrayList<Rect> cardRects = new ArrayList<Rect>();
  ArrayList<MemoItem> cardItems = new ArrayList<MemoItem>();
  ArrayList<MemoRow> rows = new ArrayList<MemoRow>();
  ArrayList<Rect> delRects = new ArrayList<Rect>();          // 挿入したファイルの「×」
  ArrayList<MemoBlock> delBlocks = new ArrayList<MemoBlock>();

  // ---- スクロール ----
  Rect rBar = new Rect();            // スクロールバーのつまみ
  float barTop = 0, barRange = 0;    // つまみが動ける範囲
  boolean dragging = false;          // つまみをドラッグ中
  boolean barTouch = false;          // 【Android】スクロールバーに触れて始まったタッチ（タップとして扱わない）
  float dragOffset = 0;

  PFont fCardTitle, fCardSub, fMenu, fHead, fLine;

  MemoScreen() {
    String base = pickFont();
    fCardTitle = createFont(base, g(0.55), true);
    fCardSub   = createFont(base, g(0.38), true);
    fMenu      = createFont(base, g(0.48), true);
    fHead      = createFont(base, g(0.4), true);
    fLine      = createFont(base, g(0.55), true);
  }

  // ============================================================
  //  開く・戻る
  // ============================================================
  void enter() {
    menuOpen = false;
    addOpen = false;
    viewerImg = null;
    path.clear();
    resetFinders();
    scroll = 0;
    memo.load();
  }

  void resetFinders() {
    listQuery = ""; fTag = ""; fColor = -1; fDate = 0; fKind = 0;
    textQuery = ""; matchIndex = 0;
  }

  MemoItem current() { return path.isEmpty() ? null : path.get(path.size() - 1); }
  boolean inText() { MemoItem c = current(); return c != null && !c.isFolder(); }
  color headColor() { MemoItem c = current(); return c == null ? GREEN : c.col(); }

  void open(MemoItem it) {
    path.add(it);
    scroll = 0;
    menuOpen = false;
    addOpen = false;
    listQuery = "";
    textQuery = "";
    matchIndex = 0;
  }

  void back() {
    menuOpen = false;
    addOpen = false;
    if (viewerImg != null) { viewerImg = null; return; }
    if (path.isEmpty()) {
      go(hubScreen);
      return;
    }
    path.remove(path.size() - 1);
    scroll = 0;
    listQuery = "";
    textQuery = "";
  }

  // ============================================================
  //  描画
  // ============================================================
  void draw() {
    if (pendingBack) { pendingBack = false; back(); }
    MemoItem made = memo.takeCreated();
    if (made != null && !made.isFolder()) {
      MemoItem cur = current();
      String cid = cur == null ? null : cur.id;
      if (cid == null ? made.parentId == null : cid.equals(made.parentId)) open(made);
    }

    color hc = headColor();
    if (inText()) {
      background(lerpColor(hc, PAPER, 0.9));
      drawText(current());
    } else {
      background(lerpColor(hc, PAPER, 0.75));
      drawList();
    }
    drawBanner();
    drawHeader(hc);
    if (canAdd()) drawFab(hc);
    if (menuOpen) drawMenu(hc);
    drawToast();
    if (viewerImg != null) drawViewer();
  }

  boolean canAdd() { return !inText() && memo.loaded; }

  // ---- 上のバー（＜ ／ 場所 ／ ⋮） ----
  void drawHeader(color hc) {
    noStroke();
    fill(hc);
    rect(0, 0, width, g(1));

    rBack.set(0, 0, g(1), g(1));
    boolean hb = rBack.hit(mouseX, mouseY) && viewerImg == null;
    if (hb) setCursor(HAND);
    stroke(PAPER);
    strokeWeight(g(0.07));
    float bx = g(0.3) - (hb ? g(0.04) : 0);
    line(bx + g(0.4), g(0.25), bx, g(0.5));
    line(bx, g(0.5), bx + g(0.4), g(0.75));
    noStroke();
    if (hb) shadeCircle(g(0.5), g(0.5), g(0.8));   // 触れている間は黒い透かし

    rMenuBtn.set(g(8), 0, g(1), g(1));
    boolean hm = rMenuBtn.hit(mouseX, mouseY) && viewerImg == null;
    if (hm) setCursor(HAND);
    if (menuOpen) {
      // 開いている場所の名前
      fill(255, 70);
      rect(g(1.125), g(0.125), g(6.75), g(0.75));
      fill(PAPER);
      textFont(fHead);
      textAlign(LEFT, CENTER);
      text(fitText(placeText(), g(6.4)), g(1.35), g(0.48));
      // ×
      stroke(PAPER);
      strokeWeight(g(0.07));
      line(g(8.2), g(0.25), g(8.7), g(0.75));
      line(g(8.7), g(0.25), g(8.2), g(0.75));
      noStroke();
    } else {
      // ⋮
      fill(PAPER);
      for (int k = -1; k <= 1; k++) ellipse(g(8.475), g(0.5) + k * g(0.25), g(0.16), g(0.16));
    }
    if (hm) shadeCircle(g(8.45), g(0.5), g(0.8));
  }

  String placeText() {
    StringBuilder sb = new StringBuilder("メモ");
    for (MemoItem it : path) sb.append("＞").append(it.displayTitle());
    return sb.toString();
  }

  // ============================================================
  //  一覧（テキストとフォルダのカード）
  // ============================================================
  ArrayList<MemoItem> visibleItems() {
    MemoItem cur = current();
    ArrayList<MemoItem> src = memo.childrenOf(cur == null ? null : cur.id);

    long now = System.currentTimeMillis();
    long[] since = {
      0,
      startOfTodayMillis(),   // 【Android】java.time の代わり
      now - 7L * 86400000L, now - 30L * 86400000L, now - 365L * 86400000L
    };
    String q = listQuery, tag = fTag;
    ArrayList<MemoItem> out = new ArrayList<MemoItem>();
    for (MemoItem it : src) {
      if (fKind == 1 && it.isFolder()) continue;
      if (fKind == 2 && !it.isFolder()) continue;
      if (fColor >= 0 && !it.colorHex.equalsIgnoreCase(MEMO_COLORS[fColor])) continue;
      if (tag.length() > 0 && !it.tags.contains(tag)) continue;
      if (fDate > 0 && it.createdMillis() < since[fDate]) continue;
      if (q.length() > 0 && !(it.title.contains(q) || (!it.isFolder() && it.plainText().contains(q)))) continue;
      out.add(it);
    }

    final int mode = sortMode;
    final java.text.Collator coll = java.text.Collator.getInstance(java.util.Locale.JAPANESE);
    java.util.Collections.sort(out, new java.util.Comparator<MemoItem>() {
      public int compare(MemoItem a, MemoItem b) {
        switch (mode) {
          case 1: return Long.compare(a.createdMillis(), b.createdMillis());
          case 2: return Long.compare(b.updatedMillis(), a.updatedMillis());
          case 3: return Long.compare(a.updatedMillis(), b.updatedMillis());
          case 4: return coll.compare(a.displayTitle(), b.displayTitle());
          case 5: return coll.compare(b.displayTitle(), a.displayTitle());
          default: return Long.compare(b.createdMillis(), a.createdMillis());
        }
      }
    });
    return out;
  }

  int childCountOf(MemoItem it) { return memo.childCount(it.id); }

  void drawList() {
    ArrayList<MemoItem> list = visibleItems();
    float x = g(0.275), top = g(1.5), slot = g(2.5), cardH = g(2);
    float contentBottom = top + max(0, list.size() - 1) * slot + cardH + g(2.2);   // 右下の＋に隠れないよう余白
    maxScroll = max(0, contentBottom - height);
    scroll = constrain(scroll, 0, maxScroll);

    cardRects.clear();
    cardItems.clear();
    boolean blocked = menuOpen || addOpen || viewerImg != null || dialogOpen;
    for (int i = 0; i < list.size(); i++) {
      float y = top + i * slot - scroll;
      if (y > height || y + cardH < g(1)) continue;
      MemoItem it = list.get(i);
      Rect r = new Rect().set(x, y, g(7.975), cardH);
      boolean h = !blocked && !touchMoved && r.hit(mouseX, mouseY) && mouseY > g(1.5);   // 【Android】スクロール中は透かしを出さない
      if (h) setCursor(HAND);
      drawCard(it, x, y, h);
      cardRects.add(r);
      cardItems.add(it);
    }

    // 空のとき・読み込み中
    String msg = null;
    if (!memo.loaded) msg = memo.lastError.length() > 0 ? memo.lastError : "読み込み中…";
    else if (list.isEmpty()) {
      if (listQuery.length() > 0 || filterActive()) msg = "見つかりませんでした";
      else msg = "まだ何もありません\n右下の＋から作れます";
    }
    if (msg != null) {
      fill(GRAY);
      textFont(fText);
      textAlign(CENTER, CENTER);
      text(msg, g(0.5), g(5), g(8), g(4));
    }

    drawScrollbar();
  }

  // ============================================================
  //  スクロールバー（ドラッグ・クリックでも動かせる）
  // ============================================================
  void drawScrollbar() {
    rBar.set(0, 0, 0, 0);
    if (maxScroll <= 0) { dragging = false; return; }
    float areaTop = g(1.5), areaH = height - g(0.3) - areaTop;
    float viewH = height - g(1);
    float barH = max(g(0.8), areaH * viewH / (viewH + maxScroll));
    barTop = areaTop;
    barRange = areaH - barH;
    rBar.set(g(8.4), areaTop + barRange * scroll / maxScroll, g(0.45), barH);
    boolean h = dragging || (overBar(mouseX, mouseY) && !menuOpen && viewerImg == null);
    if (h) setCursor(HAND);
    noStroke();
    fill(dragging ? #555555 : (h ? #6E6E6E : #888888));
    rect(rBar.x, rBar.y, rBar.w, rBar.h, g(0.225));
  }

  // つかみやすいよう、横は少し広めに判定する
  boolean overBar(float mx, float my)   { return rBar.w > 0 && mx >= g(8.2) && my >= rBar.y && my <= rBar.y + rBar.h; }
  boolean overTrack(float mx, float my) { return rBar.w > 0 && mx >= g(8.2) && my >= barTop && my <= barTop + barRange + rBar.h; }

  // つまみの上端を barY に動かしたときの位置へスクロール
  void scrollToBar(float barY) {
    if (barRange > 0) scroll = constrain((barY - barTop) / barRange, 0, 1) * maxScroll;
  }

  // 【Android】スクロールバーのつまみをつかんでいればそれを動かし、それ以外は指のドラッグで一覧・本文をスクロール
  void mouseDragged() {
    if (dragging) { scrollToBar(mouseY - dragOffset); return; }
    if (touchMoved && viewerImg == null && !menuOpen && !dialogOpen) scroll -= dragDY;
  }
  void mouseReleased() { dragging = false; barTouch = false; }

  // 【Android】指が触れた瞬間：スクロールバーなら、つまみをつかむ（溝ならそこへ移動してつかむ）
  void touchStart() {
    barTouch = false;
    if (dialogOpen || viewerImg != null || menuOpen || addOpen) return;
    boolean onFab = canAdd() && dist(mouseX, mouseY, rFab.x + rFab.w / 2, rFab.y + rFab.h / 2) < rFab.w / 2;
    if (!onFab && overTrack(mouseX, mouseY)) {
      if (overBar(mouseX, mouseY)) dragOffset = mouseY - rBar.y;
      else { dragOffset = rBar.h / 2; scrollToBar(mouseY - dragOffset); }
      dragging = true;
      barTouch = true;
    }
  }

  void drawCard(MemoItem it, float x, float y, boolean hover) {
    float w = g(7.975), h = g(2), sh = g(0.05);
    color c = it.col();
    color bg = lerpColor(c, PAPER, 0.88);
    noStroke();
    if (it.isFolder()) {
      float tabW = g(2), tabH = g(0.5), r = g(0.3);
      fill(INK);
      rect(x + sh, y + tabH + sh, w, h - tabH, 0, 0, r, r);   // 影
      fill(MEMO_TAB);
      rect(x, y, tabW, tabH);                                  // タブ
      fill(INK);
      rect(x + tabW, y + sh, sh, tabH - sh);
      fill(bg);
      rect(x, y + tabH, w, h - tabH, 0, 0, r, r);              // 本体
      fill(c);
      rect(x, y, g(0.225), h, 0, 0, 0, r);                     // 色の帯
      fill(INK);
      textFont(fCardSub);
      textAlign(CENTER, CENTER);
      text(childCountOf(it), x + tabW / 2 + g(0.1), y + tabH / 2 - g(0.02));   // 中身の数
    } else {
      fill(INK);
      rect(x + sh, y + sh, w, h);                              // 影
      fill(bg);
      rect(x, y, w, h);                                        // 本体
      fill(c);
      rect(x, y, g(0.225), h);                                 // 色の帯
    }
    // タイトル
    fill(INK);
    textFont(fCardTitle);
    textAlign(LEFT, BASELINE);
    text(fitText(it.displayTitle(), w - g(1)), x + g(0.425), y + g(1.22));
    // タグ
    drawTagIcon(x + g(0.6), y + g(1.68), GRAY);
    fill(GRAY);
    textFont(fCardSub);
    textAlign(LEFT, CENTER);
    String tl = it.tags.isEmpty() ? "タグなし" : it.tagLine();
    text(fitText(": " + tl, w - g(1.3)), x + g(0.85), y + g(1.66));
    // 触れている間は黒い透かし（カードの形に合わせる）
    if (hover) {
      if (it.isFolder()) {
        shadeRect(x, y, g(2), g(0.5), 0);
        shadeRect(x, y + g(0.5), w, h - g(0.5), 0, 0, g(0.3), g(0.3));
      } else {
        shadeRect(x, y, w, h, 0);
      }
    }
  }

  void drawTagIcon(float cx, float cy, color c) {
    float s = g(0.17);
    pushMatrix();
    translate(cx, cy);
    rotate(-QUARTER_PI);
    noStroke();
    fill(c);
    beginShape();
    vertex(-s, 0); vertex(-s * 0.45, -s * 0.6); vertex(s, -s * 0.6); vertex(s, s * 0.6); vertex(-s * 0.45, s * 0.6);
    endShape(CLOSE);
    fill(PAPER);
    ellipse(-s * 0.35, 0, s * 0.35, s * 0.35);
    popMatrix();
  }

  // ---- 右下の＋（テキスト／フォルダを追加） ----
  void drawFab(color hc) {
    float cx = g(7.975), cy = height - g(1.025), d = g(1.55);   // 【Android】画面の下端から
    rFab.set(cx - d / 2, cy - d / 2, d, d);
    if (addOpen) {
      boolean canFolder = path.size() < MEMO_MAX_FOLDER_DEPTH;   // いまのフォルダの深さ（一番上 = 0）
      drawAddOption(rAddText.set(g(4.8), height - g(4.25), g(4), g(1.05)), "テキスト", false, true, hc);
      drawAddOption(rAddFolder.set(g(4.8), height - g(3.125), g(4), g(1.1)), canFolder ? "フォルダ" : "3重まで", true, canFolder, hc);
    }
    boolean h = dist(mouseX, mouseY, cx, cy) < d / 2 && viewerImg == null;
    if (h) setCursor(HAND);
    noStroke();
    fill(INK);
    ellipse(cx + g(0.06), cy + g(0.06), d, d);
    fill(hc);
    ellipse(cx, cy, d, d);
    // ＋ を回して × にする（開くと 135°、閉じると 0° へ、歯車と同じようにイージング）
    float target = addOpen ? 3 * QUARTER_PI : 0;
    fabAngle += (target - fabAngle) * 0.2;
    pushMatrix();
    translate(cx, cy);
    rotate(fabAngle);
    stroke(PAPER);
    strokeWeight(g(0.07));
    float s = g(0.4);
    line(-s, 0, s, 0);
    line(0, -s, 0, s);
    popMatrix();
    noStroke();
    if (h) shadeCircle(cx, cy, d);
  }

  void drawAddOption(Rect r, String label, boolean folder, boolean enabled, color hc) {
    boolean h = enabled && r.hit(mouseX, mouseY);
    if (h) setCursor(HAND);
    color c = enabled ? hc : lerpColor(hc, #999999, 0.7);
    noStroke();
    fill(INK);
    rect(r.x + g(0.06), r.y + g(0.06), r.w, r.h);
    fill(c);
    rect(r.x, r.y, r.w, r.h);
    // アイコン
    float ix = r.x + g(0.65), iy = r.y + r.h / 2, s = g(0.3);
    if (folder) {
      fill(PAPER);
      rect(ix - s, iy - s * 0.75, s * 0.9, s * 0.4, g(0.05));
      rect(ix - s, iy - s * 0.55, s * 2, s * 1.4, g(0.08));
    } else {
      noFill();
      stroke(PAPER);
      strokeWeight(g(0.05));
      rect(ix - s, iy - s, s * 2, s * 2, g(0.12));
      for (int k = -1; k <= 1; k++) line(ix - s * 0.45, iy + k * s * 0.45, ix + s * 0.45, iy + k * s * 0.45);
      noStroke();
    }
    fill(PAPER);
    textFont(fCardTitle);
    textAlign(LEFT, CENTER);
    text(label, r.x + g(1.4), iy - g(0.03));
    if (h) shadeRect(r.x, r.y, r.w, r.h, 0);
  }

  // ============================================================
  //  テキスト（罫線の紙に文章と挿入したファイル）
  // ============================================================
  void drawText(MemoItem it) {
    color c = it.col();
    float x0 = g(0.3), lineL = g(0.225), lineR = g(8.775), top = g(1), rowH = g(1);
    float textW = lineR - x0 - g(0.15);

    delRects.clear();
    delBlocks.clear();

    // 行を組み立てる
    rows = layoutRows(it, textW);
    int totalRows = 0;
    for (MemoRow r : rows) totalRows = max(totalRows, r.start + r.span);
    maxScroll = max(0, top + (totalRows + 2) * rowH - height);

    // 検索：見つかった行を集める
    String q = textQuery;
    matchRows.clear();
    if (q.length() > 0) {
      for (MemoRow r : rows) {
        if (r.file) continue;
        int from = 0, k;
        while ((k = r.line.indexOf(q, from)) >= 0) { matchRows.add(r.start); from = k + q.length(); }
      }
      if (matchRows.size() > 0) matchIndex = constrain(matchIndex, 0, matchRows.size() - 1);
      if (jumpPending && matchRows.size() > 0) {
        scroll = top + matchRows.get(matchIndex) * rowH - g(4);
        jumpPending = false;
      }
    }
    scroll = constrain(scroll, 0, maxScroll);

    // 罫線（画像の途中には引かない）
    boolean[] noLine = new boolean[totalRows + 1];
    for (MemoRow r : rows) for (int k = r.start; k < r.start + r.span - 1; k++) noLine[k] = true;
    stroke(lerpColor(c, PAPER, 0.45));
    strokeWeight(g(0.0125));
    int firstSlot = max(0, floor(scroll / rowH) - 1);
    int lastSlot = firstSlot + ceil(height / rowH) + 2;
    for (int k = firstSlot; k <= lastSlot; k++) {
      if (k < totalRows && noLine[k]) continue;
      float y = top + (k + 1) * rowH - scroll;
      line(lineL, y, lineR, y);
    }
    noStroke();

    // 中身（【Android】clip() は使わない。上にはみ出した分は、あとで描く上のバーで隠れる）
    int matchNo = 0;
    for (MemoRow r : rows) {
      float y0 = top + r.start * rowH - scroll;
      if (y0 > height || y0 + r.span * rowH < top) {
        if (!r.file && q.length() > 0) matchNo += countIn(r.line, q);
        continue;
      }
      if (!r.file) {
        textFont(fLine);
        // マーカー
        if (q.length() > 0) {
          int from = 0, k;
          while ((k = r.line.indexOf(q, from)) >= 0) {
            float mx = x0 + textWidth(r.line.substring(0, k));
            fill(matchNo == matchIndex ? #FF9F43 : MEMO_MARK, 220);
            rect(mx, y0 + g(0.2), textWidth(q), rowH - g(0.3));
            from = k + q.length();
            matchNo++;
          }
        }
        fill(INK);
        textAlign(LEFT, BASELINE);
        text(r.line, x0, y0 + rowH - g(0.22));
      } else if (r.b.isImage()) {
        drawImageBlock(r.b, g(0.475), y0 + g(0.19), c);
      } else {
        drawFileBlock(r.b, y0, c);
      }
    }
    // 文章に指が触れている間は、その段落（タップで編集する範囲）に黒い透かし（スクロール中は出さない）
    MemoRow hr = (!touchMoved && mousePressed && !menuOpen && viewerImg == null && mouseY > top && !overTrack(mouseX, mouseY) && !overDelete()) ? rowAt(mouseY) : null;
    if (hr != null && !hr.file) {
      int first = hr.start, last = hr.start;
      for (MemoRow r : rows) if (r.b == hr.b) { first = min(first, r.start); last = max(last, r.start); }
      shadeRect(lineL, top + first * rowH - scroll, lineR - lineL, (last - first + 1) * rowH, 0);
    }
    drawScrollbar();

    // 何も書いていないとき
    if (rows.isEmpty() || (rows.size() == 1 && !rows.get(0).file && rows.get(0).line.length() == 0)) {
      fill(GRAY);
      textFont(fText);
      textAlign(LEFT, BASELINE);
      text("ここをタップして書き始めます", x0, top + rowH - g(0.25) - scroll);
    }

    // 本文の上ではカーソルを変える
    if (!menuOpen && viewerImg == null && mouseY > top && rowAt(mouseY) != null) setCursor(HAND);
  }

  boolean overDelete() {
    for (Rect r : delRects) if (r.hit(mouseX, mouseY)) return true;
    return false;
  }

  int countIn(String s, String q) {
    int n = 0, from = 0, k;
    while ((k = s.indexOf(q, from)) >= 0) { n++; from = k + q.length(); }
    return n;
  }

  ArrayList<MemoRow> layoutRows(MemoItem it, float textW) {
    ArrayList<MemoRow> out = new ArrayList<MemoRow>();
    ArrayList<MemoBlock> content = it.content;   // 参照を 1 回だけ取る（裏で差し替えられても安全）
    int slot = 0;
    textFont(fLine);
    for (int i = 0; i < content.size(); i++) {
      MemoBlock b = content.get(i);
      if (b.isText()) {
        for (String l : wrapLines(b.text, textW)) {
          MemoRow r = new MemoRow();
          r.block = i; r.b = b; r.line = l; r.start = slot;
          out.add(r);
          slot++;
        }
      } else {
        MemoRow r = new MemoRow();
        r.block = i; r.b = b; r.file = true; r.start = slot;
        if (b.isImage()) {
          float ih = b.img != null ? b.img.height : g(3.6);
          r.span = max(1, ceil((ih + g(0.4)) / g(1)));
        }
        out.add(r);
        slot += r.span;
      }
    }
    return out;
  }

  MemoRow rowAt(float my) {
    float slot = (my - g(1) + scroll) / g(1);
    for (MemoRow r : rows) if (slot >= r.start && slot < r.start + r.span) return r;
    return null;
  }

  void drawImageBlock(MemoBlock b, float x, float y, color c) {
    if (b.img != null) {
      image(b.img, x, y);
      boolean hv = mouseX >= x && mouseX <= x + b.img.width && mouseY >= y && mouseY <= y + b.img.height;
      if (hv && !touchMoved && !menuOpen && viewerImg == null) shadeRect(x, y, b.img.width, b.img.height, 0);   // タップで拡大できる
      drawDeleteButton(b, x + b.img.width - g(0.3), y + g(0.3), true);   // 【Android】マウスを乗せられないので常に表示
      return;
    }
    memo.loadBlockImage(b, g(8.2), g(4.6));
    // 読み込むまでの仮の四角（画像のアイコン）
    float w = g(4.05), h = g(3.6);
    noStroke();
    fill(c);
    rect(x, y, w, h);
    float cx = x + w / 2, cy = y + h / 2, s = g(0.55);
    noFill();
    stroke(PAPER);
    strokeWeight(g(0.045));
    rect(cx - s, cy - s * 0.7, s * 2, s * 1.4, g(0.15));
    ellipse(cx - s * 0.45, cy - s * 0.2, s * 0.4, s * 0.4);
    line(cx - s * 0.85, cy + s * 0.45, cx - s * 0.1, cy + s * 0.05);
    line(cx - s * 0.1, cy + s * 0.05, cx + s * 0.35, cy - s * 0.3);
    line(cx + s * 0.35, cy - s * 0.3, cx + s * 0.85, cy + s * 0.45);
    noStroke();
    if (b.imgFailed) {
      fill(PAPER);
      textFont(fSmall);
      textAlign(CENTER, CENTER);
      text("画像を読み込めませんでした", cx, y + h - g(0.35));
    }
    drawDeleteButton(b, x + w - g(0.3), y + g(0.3), true);   // 【Android】常に表示
  }

  void drawFileBlock(MemoBlock b, float y0, color c) {
    float x = g(0.3), y = y0 + g(0.15), w = g(8.35), h = g(0.7);
    boolean hv = mouseY > y && mouseY < y + h && !menuOpen;
    noStroke();
    fill(lerpColor(c, PAPER, 0.7));
    rect(x, y, w, h, g(0.1));
    if (hv) shadeRect(x, y, w, h, g(0.1));
    // ファイルのアイコン
    float ix = x + g(0.4), iy = y + h / 2, s = g(0.2);
    fill(c);
    beginShape();
    vertex(ix - s * 0.8, iy - s); vertex(ix + s * 0.3, iy - s); vertex(ix + s * 0.8, iy - s * 0.5);
    vertex(ix + s * 0.8, iy + s); vertex(ix - s * 0.8, iy + s);
    endShape(CLOSE);
    fill(INK);
    textFont(fText);
    textAlign(LEFT, CENTER);
    String sz = memoSizeText(b.size);
    text(fitText(b.name, w - g(2.2)), x + g(0.8), iy - g(0.02));
    fill(GRAY);
    textFont(fSmall);
    textAlign(RIGHT, CENTER);
    text(sz + "  開く", x + w - g(0.65), iy);
    drawDeleteButton(b, x + w - g(0.3), iy, true);   // 【Android】常に表示
  }

  // 挿入したファイルの「×」
  void drawDeleteButton(MemoBlock b, float cx, float cy, boolean show) {
    if (!show || menuOpen || viewerImg != null) return;
    float d = g(0.42);
    float t = g(0.3);   // 【Android】指で押しやすいよう、判定は見た目より少し広く
    Rect r = new Rect().set(cx - d / 2 - t, cy - d / 2 - t, d + t * 2, d + t * 2);
    boolean h = r.hit(mouseX, mouseY);
    if (h) setCursor(HAND);
    noStroke();
    if (h) fill(MEMO_RED); else fill(0, 150);
    ellipse(cx, cy, d, d);
    stroke(PAPER);
    strokeWeight(g(0.035));
    float s = d * 0.22;
    line(cx - s, cy - s, cx + s, cy + s);
    line(cx + s, cy - s, cx - s, cy + s);
    noStroke();
    delRects.add(r);
    delBlocks.add(b);
  }

  // ============================================================
  //  検索・絞込みの帯（上のバーのすぐ下）
  // ============================================================
  boolean filterActive() { return fTag.length() > 0 || fColor >= 0 || fDate > 0 || fKind > 0; }

  void drawBanner() {
    rBannerClose.set(0, 0, 0, 0);
    rPrev.set(0, 0, 0, 0);
    rNext.set(0, 0, 0, 0);
    String label = null;
    if (inText()) {
      if (textQuery.length() > 0) {
        int n = matchRows.size();
        label = "「" + textQuery + "」 " + (n == 0 ? "0件" : (matchIndex + 1) + " / " + n);
      }
    } else {
      ArrayList<String> parts = new ArrayList<String>();
      if (listQuery.length() > 0) parts.add("検索「" + listQuery + "」");
      if (filterActive()) parts.add(filterText());
      if (!parts.isEmpty()) label = join(parts.toArray(new String[0]), " ／ ");
    }
    if (label == null) return;

    float x = g(0.275), y = g(1.06), w = g(7.975), h = g(0.42);
    noStroke();
    fill(PAPER, 235);
    rect(x, y, w, h, g(0.21));
    fill(INK);
    textFont(fSmall);
    textAlign(LEFT, CENTER);
    float right = x + w - g(0.5);
    if (inText() && matchRows.size() > 0) right -= g(1.1);
    text(fitText(label, right - x - g(0.25)), x + g(0.2), y + h / 2 - g(0.01));

    // ▲ ▼（次の・前の見つかった場所へ）
    if (inText() && matchRows.size() > 0) {
      rPrev.set(x + w - g(1.55), y, g(0.5), h);
      rNext.set(x + w - g(1.0), y, g(0.5), h);
      fill(INK);
      float px = rPrev.x + rPrev.w / 2, nx = rNext.x + rNext.w / 2, cy = y + h / 2, s = g(0.1);
      triangle(px - s, cy + s * 0.6, px + s, cy + s * 0.6, px, cy - s * 0.7);
      triangle(nx - s, cy - s * 0.6, nx + s, cy - s * 0.6, nx, cy + s * 0.7);
      if (rPrev.hit(mouseX, mouseY)) { setCursor(HAND); shadeRect(rPrev.x, rPrev.y, rPrev.w, rPrev.h, g(0.1)); }
      if (rNext.hit(mouseX, mouseY)) { setCursor(HAND); shadeRect(rNext.x, rNext.y, rNext.w, rNext.h, g(0.1)); }
    }
    // ×（解除）
    rBannerClose.set(x + w - g(0.5), y, g(0.5), h);
    boolean hc2 = rBannerClose.hit(mouseX, mouseY);
    if (hc2) setCursor(HAND);
    stroke(GRAY);
    strokeWeight(g(0.03));
    float cx = rBannerClose.x + rBannerClose.w / 2, cy = y + h / 2, s = g(0.08);
    line(cx - s, cy - s, cx + s, cy + s);
    line(cx + s, cy - s, cx - s, cy + s);
    noStroke();
    if (hc2) shadeRect(rBannerClose.x, rBannerClose.y, rBannerClose.w, rBannerClose.h, g(0.21));
  }

  String filterText() {
    ArrayList<String> p = new ArrayList<String>();
    if (fTag.length() > 0) p.add("タグ:" + fTag);
    if (fColor >= 0) p.add(MEMO_COLOR_NAMES[fColor]);
    if (fDate > 0) p.add(DATE_NAMES[fDate]);
    if (fKind > 0) p.add(KIND_NAMES[fKind]);
    return "絞込み " + join(p.toArray(new String[0]), "・");
  }

  // ============================================================
  //  右上のメニュー
  // ============================================================
  ArrayList<String> menuEntries() {
    ArrayList<String> m = new ArrayList<String>();
    boolean opened = current() != null;
    if (opened) m.add("編集");
    m.add("検索");
    if (inText()) { m.add("挿入"); m.add("チャットへ"); m.add("AIへ"); }
    if (!inText()) { m.add("絞込み"); m.add("ソート"); }
    if (opened) m.add("削除");
    return m;
  }

  void drawMenu(color hc) {
    ArrayList<String> ids = menuEntries();
    float x = g(5.875), w = g(2.975), ih = g(0.75), y0 = g(1.16);
    menuRects.clear();
    menuIds.clear();
    noStroke();
    fill(INK);
    rect(x + g(0.06), y0 + g(0.06), w, ih * ids.size());   // 影
    for (int i = 0; i < ids.size(); i++) {
      String id = ids.get(i);
      Rect r = new Rect().set(x, y0 + i * ih, w, ih);
      boolean h = r.hit(mouseX, mouseY);
      if (h) setCursor(HAND);
      boolean del = id.equals("削除");
      color bg = del ? lerpColor(MEMO_RED, PAPER, 0.8) : hc;
      color fg = del ? MEMO_RED : PAPER;
      noStroke();
      fill(bg);
      rect(r.x, r.y, r.w, r.h);
      if (i > 0) {
        stroke(lerpColor(hc, PAPER, 0.35));
        strokeWeight(g(0.0125));
        line(r.x, r.y, r.x + r.w, r.y);
        noStroke();
      }
      drawMenuIcon(id, r.x + g(0.45), r.y + ih / 2, fg);
      fill(fg);
      textFont(fMenu);
      float tw = textWidth(id), maxW = g(2.1);
      if (tw > maxW) textSize(g(0.48) * maxW / tw);   // 長い名前は小さくして収める
      textAlign(CENTER, CENTER);
      text(id, r.x + g(1.85), r.y + ih / 2 - g(0.03));
      if (h) shadeRect(r.x, r.y, r.w, r.h, 0);   // 触れている間は黒い透かし
      menuRects.add(r);
      menuIds.add(id);
    }
  }

  // メニューのアイコン（すべて図形で描く）
  void drawMenuIcon(String id, float cx, float cy, color c) {
    float s = g(0.2);
    stroke(c);
    strokeWeight(g(0.05));
    noFill();
    if (id.equals("編集")) {
      rect(cx - s, cy - s * 0.8, s * 1.7, s * 1.7, g(0.08));
      line(cx - s * 0.1, cy + s * 0.2, cx + s * 1.0, cy - s * 0.9);
    } else if (id.equals("検索")) {
      ellipse(cx + s * 0.2, cy - s * 0.2, s * 1.3, s * 1.3);
      line(cx - s * 0.3, cy + s * 0.3, cx - s * 0.9, cy + s * 0.9);
    } else if (id.equals("絞込み")) {
      noStroke();
      fill(c);
      triangle(cx - s, cy - s * 0.8, cx + s, cy - s * 0.8, cx, cy + s * 0.2);
      rect(cx - s * 0.15, cy, s * 0.3, s * 0.85);
    } else if (id.equals("ソート")) {
      line(cx - s * 0.8, cy - s * 0.2, cx, cy - s);
      line(cx, cy - s, cx + s * 0.8, cy - s * 0.2);
      line(cx - s * 0.8, cy + s * 0.2, cx, cy + s);
      line(cx, cy + s, cx + s * 0.8, cy + s * 0.2);
    } else if (id.equals("挿入")) {
      line(cx, cy - s, cx, cy + s * 0.35);
      line(cx - s * 0.5, cy - s * 0.5, cx, cy - s);
      line(cx + s * 0.5, cy - s * 0.5, cx, cy - s);
      line(cx - s, cy + s * 0.3, cx - s, cy + s);
      line(cx - s, cy + s, cx + s, cy + s);
      line(cx + s, cy + s, cx + s, cy + s * 0.3);
    } else if (id.equals("チャットへ")) {
      rect(cx - s, cy - s * 0.75, s * 2, s * 1.3, g(0.08));   // 吹き出し
      line(cx - s * 0.45, cy + s * 0.55, cx - s * 0.7, cy + s);
      line(cx - s * 0.7, cy + s, cx - s * 0.05, cy + s * 0.55);
    } else if (id.equals("AIへ")) {
      noStroke();
      fill(c);
      float k = s * 0.25;   // きらめき（4 つの角）
      beginShape();
      vertex(cx, cy - s); vertex(cx + k, cy - k); vertex(cx + s, cy); vertex(cx + k, cy + k);
      vertex(cx, cy + s); vertex(cx - k, cy + k); vertex(cx - s, cy); vertex(cx - k, cy - k);
      endShape(CLOSE);
    } else if (id.equals("削除")) {
      noStroke();
      fill(c);
      rect(cx - s, cy - s * 0.75, s * 2, s * 0.3, g(0.03));
      rect(cx - s * 0.35, cy - s, s * 0.7, s * 0.3, g(0.03));
      rect(cx - s * 0.8, cy - s * 0.35, s * 1.6, s * 1.35, 0, 0, g(0.08), g(0.08));
      fill(lerpColor(MEMO_RED, PAPER, 0.8));
      for (int k = -1; k <= 1; k++) rect(cx + k * s * 0.45 - s * 0.08, cy - s * 0.15, s * 0.16, s * 0.95);
    }
    noStroke();
  }

  // ============================================================
  //  お知らせ・拡大表示
  // ============================================================
  void drawToast() {
    String msg = null;
    if (millis() - memo.statusAt < 2600 && memo.status.length() > 0) msg = memo.status;
    else if (memo.busy()) msg = "通信中" + dots();
    if (msg == null) return;
    textFont(fSmall);
    float w = min(g(8.4), textWidth(msg) + g(0.6)), h = g(0.55);
    float x = (width - w) / 2, y = height - g(2.75);   // 【Android】画面の下端から
    noStroke();
    fill(INK, 220);
    rect(x, y, w, h, h / 2);
    fill(PAPER);
    textAlign(CENTER, CENTER);
    text(fitText(msg, w - g(0.4)), width / 2, y + h / 2 - g(0.01));
  }

  void drawViewer() {
    noStroke();
    fill(0, 210);
    rect(0, 0, width, height);
    float sc = min(g(8.6) / viewerImg.width, (height - g(1.5)) / viewerImg.height);
    float w = viewerImg.width * sc, h = viewerImg.height * sc;
    image(viewerImg, (width - w) / 2, (height - h) / 2, w, h);
    fill(PAPER);
    textFont(fSmall);
    textAlign(CENTER, CENTER);
    text("タップで閉じる", width / 2, height - g(0.35));
    setCursor(HAND);
  }

  // ============================================================
  //  操作
  // ============================================================
  // 【Android】タップ（指を離したときに呼ばれる）
  void mousePressed() {
    if (dialogOpen) return;
    if (barTouch) return;   // スクロールバーの操作だった
    if (viewerImg != null) { viewerImg = null; return; }
    if (rBack.hit(mouseX, mouseY)) { back(); return; }
    if (rMenuBtn.hit(mouseX, mouseY)) { menuOpen = !menuOpen; addOpen = false; return; }
    if (menuOpen) {
      for (int i = 0; i < menuRects.size(); i++) {
        if (menuRects.get(i).hit(mouseX, mouseY)) { menuOpen = false; doMenu(menuIds.get(i)); return; }
      }
      menuOpen = false;   // メニューの外をクリックしたら閉じる
      return;
    }
    if (rBannerClose.hit(mouseX, mouseY)) {
      if (inText()) textQuery = "";
      else { listQuery = ""; fTag = ""; fColor = -1; fDate = 0; fKind = 0; }
      return;
    }
    if (rPrev.hit(mouseX, mouseY) && matchRows.size() > 0) { matchIndex = (matchIndex - 1 + matchRows.size()) % matchRows.size(); jumpPending = true; return; }
    if (rNext.hit(mouseX, mouseY) && matchRows.size() > 0) { matchIndex = (matchIndex + 1) % matchRows.size(); jumpPending = true; return; }

    if (canAdd()) {
      if (rFab.hit(mouseX, mouseY) && dist(mouseX, mouseY, rFab.x + rFab.w / 2, rFab.y + rFab.h / 2) < rFab.w / 2) {
        addOpen = !addOpen;
        return;
      }
      if (addOpen) {
        addOpen = false;
        if (rAddText.hit(mouseX, mouseY)) { askCreate("text"); return; }
        if (rAddFolder.hit(mouseX, mouseY)) {
          if (path.size() < MEMO_MAX_FOLDER_DEPTH) askCreate("folder");
          else memo.say("フォルダは3重までです");
          return;
        }
        return;
      }
    }

    if (inText()) clickText();
    else clickList();
  }

  void clickList() {
    if (mouseY < g(1.5)) return;
    for (int i = 0; i < cardRects.size(); i++) {
      if (cardRects.get(i).hit(mouseX, mouseY)) { open(cardItems.get(i)); return; }
    }
  }

  void clickText() {
    if (mouseY < g(1)) return;
    final MemoItem it = current();
    // 挿入したファイルの「×」：確認してから本文から取り除く
    for (int i = 0; i < delRects.size(); i++) {
      if (delRects.get(i).hit(mouseX, mouseY)) {
        final MemoBlock b = delBlocks.get(i);
        runDialog(new Runnable() { public void run() {
          String what = b.isImage() ? "画像" : "ファイル";
          if (memoConfirm("削除", what + "「" + b.name + "」をメモから削除しますか？\n元に戻せません。")) memo.removeBlock(it, b);
        }});
        return;
      }
    }
    MemoRow r = rowAt(mouseY);
    if (r != null && r.file) {
      if (r.b.isImage()) { if (r.b.full != null) viewerImg = r.b.full; }
      else memo.openFile(r.b);
      return;
    }
    if (r != null) editBlock(it, r.b);
    else editTail(it);
  }

  // 【Android】スマホの「戻る」：メニューを閉じる → 1 つ前へ（一番上ならハブへ）
  void onBack() {
    if (dialogOpen) return;
    if (menuOpen || addOpen) { menuOpen = false; addOpen = false; }
    else back();
  }

  // ---- メニューの各機能 ----
  void doMenu(String id) {
    final MemoItem cur = current();
    if (id.equals("編集")) {
      runDialog(new Runnable() { public void run() {
        if (memoEditDialog(cur, (cur.isFolder() ? "フォルダ" : "テキスト") + "を編集")) memo.save(cur);
      }});
    } else if (id.equals("検索")) {
      final boolean text = inText();
      runDialog(new Runnable() { public void run() {
        String q = memoAskLine("検索", text ? "探す文字（見つかった場所に印が付きます）" : "タイトル・内容に含まれる文字", text ? textQuery : listQuery);
        if (q == null) return;
        if (text) { textQuery = q; matchIndex = 0; jumpPending = true; }
        else { listQuery = q; scroll = 0; }
      }});
    } else if (id.equals("挿入")) {
      runDialog(new Runnable() { public void run() {
        android.net.Uri u = androidPickFile();   // 【Android】スマホのファイル選択画面
        if (u != null) memo.insertUri(cur, u);
      }});
    } else if (id.equals("チャットへ") || id.equals("AIへ")) {
      pasteTo(cur, id.equals("チャットへ"));
    } else if (id.equals("絞込み")) {
      runDialog(new Runnable() { public void run() { filterDialog(); } });
    } else if (id.equals("ソート")) {
      runDialog(new Runnable() { public void run() {
        FormField box = choiceField("並べ方", SORT_NAMES, sortMode);
        if (androidForm("ソート", new FormField[]{box})) { sortMode = box.selected; scroll = 0; }
      }});
    } else if (id.equals("削除")) {
      runDialog(new Runnable() { public void run() {
        String what = cur.isFolder() ? "フォルダ「" + cur.displayTitle() + "」と、その中身をすべて" : "「" + cur.displayTitle() + "」を";
        if (memoConfirm("削除", what + "削除しますか？\n元に戻せません。")) { memo.delete(cur); pendingBack = true; }
      }});
    }
  }

  // テキストの本文をチャット／AI の入力欄に貼り付けて、その画面を開く（送信はしない）
  // 挿入したファイル（画像など）は貼り付けず、文章だけにする
  void pasteTo(MemoItem it, boolean toChat) {
    String t = it.plainText().trim();
    if (t.length() == 0) { memo.say("貼り付ける文章がありません"); return; }
    if (toChat) {
      String cur = chatScreen.input;
      chatScreen.input = cur.trim().length() > 0 ? cur + "\n" + t : t;   // 書きかけがあれば、その続きに足す
      go(chatScreen);
    } else {
      String cur = aiScreen.input;
      aiScreen.input = cur.trim().length() > 0 ? cur + "\n" + t : t;
      go(aiScreen);
    }
  }

  void askCreate(final String kind) {
    final MemoItem cur = current();
    runDialog(new Runnable() { public void run() {
      // 名前・タグ・カラーをまとめて入力（編集と同じウィンドウ）
      MemoItem draft = new MemoItem();
      draft.kind = kind;
      if (cur != null) draft.colorHex = cur.colorHex;   // 最初の色は、入れるフォルダと同じ色
      String what = kind.equals("folder") ? "フォルダ" : "テキスト";
      if (!memoEditDialog(draft, "新しい" + what)) return;
      memo.create(draft, cur == null ? null : cur.id);
    }});
  }

  void filterDialog() {
    String[] colors = new String[MEMO_COLOR_NAMES.length + 1];
    colors[0] = "指定なし";
    for (int i = 0; i < MEMO_COLOR_NAMES.length; i++) colors[i + 1] = MEMO_COLOR_NAMES[i];
    FormField tag  = textField("タグ（空欄なら指定なし）", fTag);
    FormField col  = choiceField("カラー", colors, fColor + 1);
    FormField date = choiceField("作成日", DATE_NAMES, fDate);
    FormField kind = choiceField("種類", KIND_NAMES, fKind);
    if (!androidForm("絞込み", new FormField[]{tag, col, date, kind})) return;
    fTag = tag.text.trim();
    fColor = col.selected - 1;
    fDate = date.selected;
    fKind = kind.selected;
    scroll = 0;
  }

  // 本文のかたまりを編集（空にすると、そのかたまりを消す）
  void editBlock(final MemoItem it, final MemoBlock old) {
    runDialog(new Runnable() { public void run() {
      String t = memoAskMultiline("テキストを編集", old.text);
      if (t == null) return;
      ArrayList<MemoBlock> list = new ArrayList<MemoBlock>(it.content);
      int k = list.indexOf(old);
      if (k < 0) return;
      if (t.length() == 0 && list.size() > 1) list.remove(k);
      else list.set(k, memoTextBlock(t));
      it.content = list;
      memo.save(it);
    }});
  }

  // 本文の下の空いているところをクリック：最後の文章の続きを編集（最後がファイルなら新しく足す）
  void editTail(final MemoItem it) {
    ArrayList<MemoBlock> c = it.content;
    if (!c.isEmpty() && c.get(c.size() - 1).isText()) { editBlock(it, c.get(c.size() - 1)); return; }
    runDialog(new Runnable() { public void run() {
      String t = memoAskMultiline("テキストを追加", "");
      if (t == null || t.length() == 0) return;
      ArrayList<MemoBlock> list = new ArrayList<MemoBlock>(it.content);
      list.add(memoTextBlock(t));
      it.content = list;
      memo.save(it);
    }});
  }

  // 入力ウィンドウは画面が止まらないよう別スレッドで出す
  void runDialog(final Runnable r) {
    if (dialogOpen) return;
    dialogOpen = true;
    new Thread(new Runnable() { public void run() {
      try { r.run(); }
      catch (Exception e) { memo.say("エラーが起きました（" + e.getMessage() + "）"); }
      finally { dialogOpen = false; }
    }}).start();
  }
}

// ============================================================
//  入力ウィンドウ（【Android】Swing の代わりに、メインタブの askInput / androidConfirm / androidForm を使う）
//  どれも別スレッド（runDialog の中）から呼ぶこと
// ============================================================

// 1 行の入力（キャンセルなら null）
String memoAskLine(String title, String label, String initial) {
  String t = askInput(title, label, initial, ASK_LINE);
  return t == null ? null : t.trim();
}

// 複数行の入力（キャンセルなら null。空にしたら ""）
String memoAskMultiline(String title, String initial) {
  String t = askInput(title, "", initial, ASK_MULTI);
  return t == null ? null : t.replaceAll("\\s+$", "");
}

boolean memoConfirm(String title, String message) {
  return androidConfirm(title, message);
}

// 名前・タグ・カラーの入力（新しく作るときと編集のときの両方で使う。OK なら item を書き換えて true）
boolean memoEditDialog(MemoItem it, String dialogTitle) {
  int ci = memoColorIndex(it.colorHex);
  FormField name   = textField("名前", it.title);
  FormField tags   = textField("タグ（「,」か「、」で区切る）", it.tagLine());
  FormField colors = choiceField("カラー", MEMO_COLOR_NAMES, ci < 0 ? 2 : ci);
  if (!androidForm(dialogTitle, new FormField[]{name, tags, colors})) return false;
  String t = name.text.trim();
  it.title = t.length() > 100 ? t.substring(0, 100) : t;
  it.tags = memoParseTags(tags.text);
  it.colorHex = MEMO_COLORS[colors.selected];
  return true;
}
