/**
 * ============================================================
 *  SearchUI.pde ― チャット・AI で使う「文字検索」と「右上のメニュー」の共通部品
 * ============================================================
 *  ・TextSearch：入力した文字と同じところに印を付け、▲▼ で次・前へ移動する（メモの検索と同じ見た目）
 *      search.ask()            検索する文字を入力ウィンドウで聞く
 *      search.begin()          毎フレーム、見つかった場所を数え直す前に呼ぶ
 *      search.add(高さ)        見つかった場所（一覧の一番上からの高さ）を 1 つ足す
 *      search.finish()         数え終わったら呼ぶ
 *      search.mark(...)        1 行の中の見つかった文字に印を付ける（文字を描く前に呼ぶ）
 *      search.drawBanner(上端) 上のバーの下に「「文字」 1 / 3 ▲▼ ×」の帯を出す
 *      search.click()          帯のボタンを押したら true
 *  ・drawDropMenu()：右上の「⋮」から開くメニュー（メモのメニューと同じ見た目）
 *  【Android】PC版から変更なし（入力ウィンドウは MemoScreen.pde の memoAskLine が Android 用になっています）
 * ============================================================
 */

class TextSearch {
  volatile String query = "";       // 探している文字（空なら検索していない）
  volatile boolean asking = false;  // 入力ウィンドウを出している間
  volatile boolean jump = false;    // 次のフレームで、選んでいる場所までスクロールする
  int index = 0;                    // いま選んでいる見つかった場所（0 から）
  ArrayList<Float> ys = new ArrayList<Float>();   // 見つかった場所（一覧の一番上からの高さ）
  Rect rPrev = new Rect(), rNext = new Rect(), rClose = new Rect();

  boolean active() { return query.length() > 0; }
  int count() { return ys.size(); }

  void clear() { query = ""; index = 0; ys.clear(); }

  // 検索する文字を聞く（入力ウィンドウは画面が止まらないよう別スレッドで）
  void ask() {
    if (asking) return;
    asking = true;
    new Thread(new Runnable() { public void run() {
      try {
        String q = memoAskLine("検索", "探す文字（見つかった場所に印が付きます）", query);
        if (q != null) { query = q; index = 0; jump = q.length() > 0; }
      } finally {
        asking = false;
      }
    }}).start();
  }

  void begin() { ys.clear(); }
  void add(float contentY) { ys.add(contentY); }
  void finish() { if (count() > 0) index = constrain(index, 0, count() - 1); }

  // 選んでいる場所までスクロールするときの位置（見つかった行が見える範囲の上から 4 割あたりに来るように）
  // 動かさなくてよいときは NaN（Float.isNaN() で確かめる）
  float jumpTarget(float viewH) {
    if (!jump) return Float.NaN;
    jump = false;
    if (count() == 0) return Float.NaN;   // 見つからなかったときは動かさない
    return ys.get(index) - viewH * 0.4;
  }

  // s の中に q がいくつあるか
  int countIn(String s) {
    if (!active()) return 0;
    int n = 0, from = 0, k;
    while ((k = s.indexOf(query, from)) >= 0) { n++; from = k + query.length(); }
    return n;
  }

  // 1 行の中の見つかった文字に印を付ける。no は、これより前に見つかった数。印を付けたあとの数を返す
  // （いまの textFont で幅を測るので、文字を描くときと同じフォントにしてから呼ぶ）
  int mark(String line, float x, float y, float h, int no) {
    if (!active()) return no;
    int from = 0, k;
    while ((k = line.indexOf(query, from)) >= 0) {
      float mx = x + textWidth(line.substring(0, k));
      noStroke();
      fill(no == index ? #FF9F43 : MEMO_MARK, 220);   // 選んでいる場所はオレンジ、ほかは黄色
      rect(mx, y, textWidth(query), h);
      from = k + query.length();
      no++;
    }
    return no;
  }

  // 上のバーの下に出す帯（検索していないときは何も出さない）
  void drawBanner(float y) {
    rPrev.set(0, 0, 0, 0);
    rNext.set(0, 0, 0, 0);
    rClose.set(0, 0, 0, 0);
    if (!active()) return;
    int n = count();
    String label = "「" + query + "」 " + (n == 0 ? "0件" : (index + 1) + " / " + n);
    float x = g(0.275), w = g(8.45), h = g(0.42);
    y += g(0.06);
    noStroke();
    fill(PAPER, 235);
    rect(x, y, w, h, g(0.21));
    fill(INK);
    textFont(fSmall);
    textAlign(LEFT, CENTER);
    float right = x + w - g(0.5) - (n > 0 ? g(1.1) : 0);
    text(fitText(label, right - x - g(0.25)), x + g(0.2), y + h / 2 - g(0.01));

    // ▲ ▼（前の・次の見つかった場所へ）
    if (n > 0) {
      rPrev.set(x + w - g(1.55), y, g(0.5), h);
      rNext.set(x + w - g(1.0), y, g(0.5), h);
      fill(INK);
      float px = rPrev.x + rPrev.w / 2, nx = rNext.x + rNext.w / 2, cy = y + h / 2, s = g(0.1);
      triangle(px - s, cy + s * 0.6, px + s, cy + s * 0.6, px, cy - s * 0.7);
      triangle(nx - s, cy - s * 0.6, nx + s, cy - s * 0.6, nx, cy + s * 0.7);
      if (rPrev.hit(mouseX, mouseY)) { setCursor(HAND); shadeRect(rPrev.x, rPrev.y, rPrev.w, rPrev.h, g(0.1)); }
      if (rNext.hit(mouseX, mouseY)) { setCursor(HAND); shadeRect(rNext.x, rNext.y, rNext.w, rNext.h, g(0.1)); }
    }
    // ×（検索をやめる）
    rClose.set(x + w - g(0.5), y, g(0.5), h);
    boolean hc = rClose.hit(mouseX, mouseY);
    if (hc) setCursor(HAND);
    stroke(GRAY);
    strokeWeight(g(0.03));
    float cx = rClose.x + rClose.w / 2, cy = y + h / 2, s = g(0.08);
    line(cx - s, cy - s, cx + s, cy + s);
    line(cx + s, cy - s, cx - s, cy + s);
    noStroke();
    if (hc) shadeRect(rClose.x, rClose.y, rClose.w, rClose.h, g(0.21));
  }

  // 帯のボタンを押したら true
  boolean click() {
    if (rClose.hit(mouseX, mouseY)) { clear(); return true; }
    int n = count();
    if (n == 0) return false;
    if (rPrev.hit(mouseX, mouseY)) { index = (index - 1 + n) % n; jump = true; return true; }
    if (rNext.hit(mouseX, mouseY)) { index = (index + 1) % n; jump = true; return true; }
    return false;
  }

  // 帯の上にマウスがあるか（帯の下のメッセージを押さないように）
  boolean over() {
    return active() && mouseY > g(1) && mouseY < g(1) + g(0.54) && mouseX > g(0.275) && mouseX < g(8.725);
  }
}

// ============================================================
//  右上の「⋮」から開くメニュー（メモのメニューと同じ見た目）
//  ids の順に上から並べ、クリック判定用の四角を返す
// ============================================================
ArrayList<Rect> drawDropMenu(String[] ids, float top) {
  float x = g(5.875), w = g(2.975), ih = g(0.75), y0 = top + g(0.16);
  ArrayList<Rect> rects = new ArrayList<Rect>();
  noStroke();
  fill(INK);
  rect(x + g(0.06), y0 + g(0.06), w, ih * ids.length);   // 影
  for (int i = 0; i < ids.length; i++) {
    String id = ids[i];
    Rect r = new Rect().set(x, y0 + i * ih, w, ih);
    boolean h = r.hit(mouseX, mouseY);
    if (h) setCursor(HAND);
    noStroke();
    fill(GREEN);
    rect(r.x, r.y, r.w, r.h);
    if (i > 0) {   // 区切り線
      stroke(lerpColor(GREEN, PAPER, 0.35));
      strokeWeight(g(0.0125));
      line(r.x, r.y, r.x + r.w, r.y);
      noStroke();
    }
    float icx = r.x + g(0.45), icy = r.y + ih / 2;
    if (id.equals("性格")) drawPersonalityIcon(icx, icy, PAPER);
    else memoScreen.drawMenuIcon(id, icx, icy, PAPER);   // 検索などはメモと同じアイコン
    fill(PAPER);
    textFont(memoScreen.fMenu);
    textAlign(CENTER, CENTER);
    text(id, r.x + g(1.85), r.y + ih / 2 - g(0.03));
    if (h) shadeRect(r.x, r.y, r.w, r.h, 0);   // ホバー中は黒い透かし
    rects.add(r);
  }
  return rects;
}

// 「性格」のアイコン（丸い顔）
void drawPersonalityIcon(float cx, float cy, color c) {
  float s = g(0.2);
  noFill();
  stroke(c);
  strokeWeight(g(0.05));
  ellipse(cx, cy, s * 2, s * 2);
  noStroke();
  fill(c);
  ellipse(cx - s * 0.38, cy - s * 0.2, s * 0.3, s * 0.3);   // 目
  ellipse(cx + s * 0.38, cy - s * 0.2, s * 0.3, s * 0.3);
  noFill();
  stroke(c);
  strokeWeight(g(0.04));
  arc(cx, cy + s * 0.15, s * 0.9, s * 0.7, 0, PI);          // 口
  noStroke();
}

// 右上の「⋮」（open が true なら ×）。ホバーの透かしも描く
void drawMenuButton(Rect r, boolean open, float cy) {
  boolean hm = r.hit(mouseX, mouseY);
  if (hm) setCursor(HAND);
  if (open) {
    stroke(PAPER);
    strokeWeight(g(0.06));
    line(g(8.25), cy - g(0.22), g(8.69), cy + g(0.22));
    line(g(8.69), cy - g(0.22), g(8.25), cy + g(0.22));
    noStroke();
  } else {
    noStroke();
    fill(PAPER);
    for (int k = -1; k <= 1; k++) ellipse(g(8.475), cy + k * g(0.25), g(0.16), g(0.16));
  }
  if (hm) shadeCircle(g(8.47), cy, g(0.8));
}
