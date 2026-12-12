/**
 * ============================================================
 *  AIScreen.pde ― AI と壁打ちする画面（機能は AIAPI.pde）
 * ============================================================
 *  ・★ 見た目はここで自由に作り替えてください。機能は ai.〇〇 を呼ぶだけで動きます
 *  ・上：緑のバーと「＜」（ハブへ戻る）。真ん中にいまの性格、右端に「⋮」（メニュー）
 *        「⋮」のメニュー：「性格」（3 つの性格から選ぶ画面を出す）／「検索」（文字に印を付けて ▲▼ で移動。SearchUI.pde）
 *        会話があるときは「⋮」の左に「リセット」
 *        性格：エージェントモード（率直に答える）／先生モード（その都度ヒント）／講師モード（最小限のヒント）
 *  ・自分のメッセージ：右側の薄い緑の吹き出し
 *  ・AI のメッセージ：左にアイコン、上に名前、白い吹き出し
 *  ・下：丸い入力欄と紙飛行機（送信）
 *      入力欄をタップすると入力ウィンドウが開く。紙飛行機で送信
 *  【Android】会話は指でドラッグしてスクロール。入力欄・一覧の下端は画面の下端に合わせる
 *            スマホの「戻る」：メニュー → 閉じる／それ以外 → ハブへ
 *  ・一番下までスクロールしていないときは、右下に「一番下へ」のボタン（新しい答えが来たら緑の点）
 *
 *  ★ AI のアイコン画像
 *    性格ごとに data フォルダの「userIcon_AI_1.png」（エージェント）「userIcon_AI_2.png」（先生）
 *    「userIcon_AI_3.png」（3 つ目の性格）を丸く切り抜いて表示します。答えたあとで性格を変えても、
 *    画像が無いときは、Processing の図形で描いた顔を表示します
 *    【Android】画像の丸い切り抜き（mask）は使わず、正方形の四すみを背景の色の輪で隠して丸く見せます
 * ============================================================
 */

// ===================== ★ 見た目の設定 =====================
final String  AI_DISPLAY_NAME = "AI";             // 吹き出しの上に出す AI の名前
final String  AI_MODE_ICON_FILE = "userIcon_AI_";  // 性格ごとのアイコン（後ろに 1, 2, 3 が付く）
final boolean AI_ICON_BORDER  = true;             // アイコンのまわりに黒い枠を付けるなら true
// ===========================================================

class AIScreen extends FeatureScreen {
  String input = "";
  float scroll = 0;
  int seenVersion = -1;
  volatile boolean asking = false;   // 入力ウィンドウを出している間
  Rect rField = new Rect(), rSend = new Rect(), rReset = new Rect(), rKey = new Rect();
  float maxScroll = 0;
  boolean atBottom = true;      // 一番下まで見ているか
  boolean autoScroll = false;   // 「一番下へ」ボタンで、なめらかに下へ動かしている途中
  boolean newBelow = false;     // 下に、まだ見ていない新しい会話がある
  Rect rDown = new Rect();      // 一番下へのボタン（右下）
  boolean menuOpen = false;     // 右上の「⋮」メニュー（性格・検索）が開いているか
  boolean modeOpen = false;     // 性格を選ぶ画面が開いているか
  Rect rMenuBtn = new Rect();
  ArrayList<Rect> menuRects = new ArrayList<Rect>();
  ArrayList<Rect> modeRects = new ArrayList<Rect>();
  final String[] MENU = {"性格", "検索"};
  TextSearch search = new TextSearch();   // 文字検索（SearchUI.pde）
  int markNo = 0;               // 検索：これまでに印を付けた数（描くたびに数え直す）
  boolean markOn = true;        // false の間は印を付けない（「考え中」の吹き出し）
  float lastScroll = 0;         // 前のフレームのスクロール位置（自分で動かしたかを見分ける）

  // 色
  final color BG        = lerpColor(GREEN, PAPER, 0.88);   // 背景（とても薄い緑）
  final color MINE_FILL = lerpColor(GREEN, PAPER, 0.62);   // 自分の吹き出し

  // 大きさ（マス）
  final float HEADER_H = 1.0;     // 上の緑のバーの高さ（チャット・メモと同じ 1 マス）
  final float LINE_H = 0.3;       // 1 行の高さ
  final float PAD_X = 0.3, PAD_Y = 0.22;   // 吹き出しの内側の余白
  final float RADIUS = 0.35;      // 吹き出しの角の丸み
  final float TAIL = 0.35;        // 吹き出しのしっぽの長さ
  final float GAP = 0.45;         // メッセージどうしの間隔
  final float ICON_D = 1.0;       // AI アイコンの直径
  final float AI_X = 1.75;        // AI の吹き出しの左端
  final float MINE_RIGHT = 8.3;   // 自分の吹き出しの右端
  final float TEXT_MAX = 5.4;     // 吹き出しの中の文字の最大幅

  PImage[] modeIcons = new PImage[AI_MODE_NAMES.length];   // 性格ごとのアイコン（丸く切り抜いたもの）
  boolean iconTried = false;

  AIScreen() { super("AI", ""); }

  void enter() {
    seenVersion = -1;   // 開いたら一番下へ
    menuOpen = false;
    modeOpen = false;
    autoScroll = false;
    newBelow = false;
  }

  // 【Android】画面の下端から決める位置（スマホは 9:16 より縦長のことが多いため）
  float listBottom() { return height - g(1.7); }   // 会話の一覧の下端
  float inputY()     { return height - g(1.4); }   // 入力欄の上端

  // アイコン画像を読み込んで正方形に切り取る（最初に表示するときに 1 回だけ）
  void loadIcon() {
    if (iconTried) return;
    iconTried = true;
    int d = max(8, round(g(1.6)));   // 一番大きく描くとき（1.6マス）に合わせて作る
    for (int i = 0; i < modeIcons.length; i++) {
      PImage s = loadIfExists(AI_MODE_ICON_FILE + (i + 1));
      if (s != null) modeIcons[i] = makeRoundIcon(s, d);
    }
  }

  // ============================================================
  //  描画
  // ============================================================
  void draw() {
    loadIcon();
    background(BG);
    drawBody();
    drawHeader();   // 一覧の上に重ねて描く（スクロールした会話がバーの下に隠れる）
    if (ai.hasKey()) search.drawBanner(g(HEADER_H));   // 検索中は上のバーの下に帯
    if (menuOpen) menuRects = drawDropMenu(MENU, g(HEADER_H));
    if (modeOpen) drawModeMenu();
  }

  // 上の緑のバー（＜ ／ いまの性格 ／ リセット ／ ⋮）
  void drawHeader() {
    noStroke();
    fill(GREEN);
    rect(0, 0, width, g(HEADER_H));

    rBack.set(0, 0, g(1.2), g(HEADER_H));
    boolean hb = rBack.hit(mouseX, mouseY);
    if (hb) setCursor(HAND);
    stroke(PAPER);
    strokeWeight(g(0.06));
    float bx = g(0.3) - (hb ? g(0.04) : 0), cy = g(HEADER_H) / 2;   // チャット・メモの「＜」と同じ大きさ
    line(bx + g(0.3), cy - g(0.3), bx, cy);
    line(bx, cy, bx + g(0.3), cy + g(0.3));
    noStroke();
    if (hb) shadeCircle(g(0.5), cy, g(0.8));   // ホバー中は黒い透かし

    // いまの性格（真ん中）
    fill(PAPER);
    textFont(fSmall);
    textAlign(CENTER, CENTER);
    textSize(g(0.25));
    text(AI_MODE_NAMES[ai.getMode()], g(4.5), cy);

    // ⋮（メニュー。開いているときは ×）
    rMenuBtn.set(g(8), 0, g(1), g(HEADER_H));
    drawMenuButton(rMenuBtn, menuOpen || modeOpen, cy);

    // リセット（会話があるときだけ。「⋮」の左）
    rReset.set(0, 0, 0, 0);
    if (!ai.hasKey() || ai.getMessages().isEmpty()) return;
    textFont(fSmall);
    float tw = textWidth("リセット");
    float right = g(7.9);
    rReset.set(right - tw - g(0.3), 0, tw + g(0.45), g(HEADER_H));
    boolean h = rReset.hit(mouseX, mouseY) && !menuOpen && !modeOpen;
    if (h) setCursor(HAND);
    textAlign(RIGHT, CENTER);
    fill(PAPER, h ? 255 : 200);
    text("リセット", right, cy);
    if (h) shadeRect(right - tw - g(0.15), cy - g(0.3), tw + g(0.3), g(0.6), g(0.1));
  }

  // 性格を選ぶメニュー（右上から下に開く。いまの性格に ✓）
  void drawModeMenu() {
    float x = g(4.2), w = g(4.65), ih = g(1.0), y0 = g(HEADER_H) + g(0.1);
    int n = AI_MODE_NAMES.length;
    modeRects.clear();
    noStroke();
    fill(INK);
    rect(x + g(0.06), y0 + g(0.06), w, ih * n);   // 影
    for (int i = 0; i < n; i++) {
      Rect r = new Rect().set(x, y0 + i * ih, w, ih);
      boolean h = r.hit(mouseX, mouseY);
      if (h) setCursor(HAND);
      boolean cur = i == ai.getMode();
      noStroke();
      fill(GREEN);
      rect(r.x, r.y, r.w, r.h);
      if (i > 0) {   // 区切り線
        stroke(lerpColor(GREEN, PAPER, 0.35));
        strokeWeight(g(0.0125));
        line(r.x, r.y, r.x + r.w, r.y);
        noStroke();
      }
      // ✓（いまの性格）
      if (cur) {
        stroke(PAPER);
        strokeWeight(g(0.06));
        float cx = r.x + g(0.4), ccy = r.y + ih / 2;
        line(cx - g(0.15), ccy, cx - g(0.03), ccy + g(0.13));
        line(cx - g(0.03), ccy + g(0.13), cx + g(0.18), ccy - g(0.15));
        noStroke();
      }
      // 名前と説明
      fill(PAPER);
      textFont(fBold);
      textAlign(LEFT, CENTER);
      text(AI_MODE_NAMES[i], r.x + g(0.75), r.y + ih * 0.36);
      fill(PAPER, 210);
      textFont(fSmall);
      text(fitText(AI_MODE_DESCS[i], w - g(0.9)), r.x + g(0.75), r.y + ih * 0.7);
      if (h) shadeRect(r.x, r.y, r.w, r.h, 0);   // ホバー中は黒い透かし
      modeRects.add(r);
    }
  }

  void drawBody() {
    if (!ai.hasKey()) { drawKeySetup(); return; }

    ArrayList<AIMessage> msgs = ai.getMessages();
    float top = g(HEADER_H), bottom = listBottom();

    // 何もないとき
    if (msgs.isEmpty() && !ai.thinking) {
      drawAIIcon(g(4.5), g(6.2), g(1.6), ai.getMode());
      fill(INK); textFont(fBold); textAlign(CENTER, CENTER);
      text(AI_DISPLAY_NAME + "に質問しよう", g(4.5), g(7.55));
      fill(GRAY); textFont(fSmall);
      text("気になったこと・驚いたこと・悩みを送ると\n考えを整理して、質問を返してくれます", g(4.5), g(8.35));
    }

    // 折り返しと高さの計算
    textFont(fText);
    ArrayList<ArrayList<String>> wrapped = new ArrayList<ArrayList<String>>();
    float total = g(0.35);
    int[] found = new int[msgs.size()];      // メッセージごとの、検索で見つかった数
    search.begin();
    for (int i = 0; i < msgs.size(); i++) {
      AIMessage m = msgs.get(i);
      ArrayList<String> ls = wrapLines(m.text, g(TEXT_MAX));
      wrapped.add(ls);
      // 検索：見つかった行の高さ（一覧の一番上から）を覚えておく（エラーのお知らせは探さない）
      if (!m.error) {
        float lineTop = total + (m.mine ? 0 : g(0.35)) + g(PAD_Y);
        for (int j = 0; j < ls.size(); j++) {
          int c = search.countIn(ls.get(j));
          for (int k = 0; k < c; k++) search.add(lineTop + j * g(LINE_H));
          found[i] += c;
        }
      }
      total += blockHeight(m, ls);
    }
    search.finish();
    ArrayList<String> thinkingLines = new ArrayList<String>();
    thinkingLines.add("考え中" + dots());
    if (ai.thinking) total += g(0.35) + bubbleH(thinkingLines) + g(GAP);
    maxScroll = max(0, total - (bottom - top));
    if (ai.version != seenVersion) {
      // 新しい会話：開いたとき・一番下を見ていたとき・自分が送ったときだけ一番下へ
      boolean mineLast = !msgs.isEmpty() && msgs.get(msgs.size() - 1).mine;
      boolean stuck = atBottom && scroll == lastScroll;   // 一番下にいて、そのあと自分で動かしていない
      if (seenVersion == -1 || stuck || mineLast) scroll = maxScroll;
      else newBelow = true;   // 上を読んでいる途中なら動かさず、ボタンで知らせる
      seenVersion = ai.version;
    }
    if (autoScroll) {   // 一番下へなめらかに
      scroll += (maxScroll - scroll) * 0.25;
      if (maxScroll - scroll < 1) { scroll = maxScroll; autoScroll = false; }
    }
    float jt = search.jumpTarget(bottom - top);   // 検索：選んだ場所へ移動
    if (!Float.isNaN(jt)) { scroll = jt; autoScroll = false; }
    scroll = constrain(scroll, 0, maxScroll);
    atBottom = scroll >= maxScroll - g(0.05);
    lastScroll = scroll;
    if (atBottom) newBelow = false;

    // 会話（【Android】clip() は使わない。はみ出した分は、上のバーと下の帯で隠す）
    float y = top + g(0.35) - scroll;
    markNo = 0;
    markOn = true;
    for (int i = 0; i < msgs.size(); i++) {
      AIMessage m = msgs.get(i);
      ArrayList<String> ls = wrapped.get(i);
      float bh = blockHeight(m, ls);
      if (!(y < bottom && y + bh > top)) markNo += found[i];   // 描かない分も数だけ進める
      if (y < bottom && y + bh > top) {   // 見えている分だけ描く
        m.anim = min(1, m.anim + 0.12);
        if (m.error) drawError(ls, y);
        else if (m.mine) drawMine(ls, y, m.anim);
        else drawAI(ls, y, m.anim, m.mode >= 0 ? m.mode : ai.getMode());
      }
      y += bh;
    }
    markOn = false;   // 「考え中」には印を付けない
    if (ai.thinking) drawAI(thinkingLines, y, 1, ai.getMode());
    noStroke();
    fill(BG);
    rect(0, bottom, width, height - bottom);   // 【Android】一覧の下にはみ出した分を隠す

    // 一番下ではないとき：右下に「一番下へ」のボタン
    rDown.set(0, 0, 0, 0);
    if (!atBottom) rDown = drawScrollDownButton(g(8.0), bottom - g(0.65), newBelow);

    drawInput();
  }

  // ---- 高さ ----
  float bubbleH(ArrayList<String> ls) { return ls.size() * g(LINE_H) + g(PAD_Y) * 2; }

  float blockHeight(AIMessage m, ArrayList<String> ls) {
    if (m.error) return ls.size() * g(0.26) + g(GAP);
    if (m.mine) return bubbleH(ls) + g(GAP);
    return g(0.35) + bubbleH(ls) + g(GAP);   // AI は名前の行のぶん高い
  }

  float textW(ArrayList<String> ls) {
    textFont(fText);
    float w = 0;
    for (String l : ls) w = max(w, textWidth(l));
    return w;
  }

  // ---- 自分のメッセージ（右・薄い緑） ----
  void drawMine(ArrayList<String> ls, float y, float anim) {
    float w = textW(ls) + g(PAD_X) * 2, h = bubbleH(ls);
    float x = g(MINE_RIGHT) - w;
    float dy = (1 - anim) * g(0.15);   // 下から少し浮かび上がる
    fill(MINE_FILL, 255 * anim);
    stroke(GREEN, 255 * anim);
    strokeWeight(g(0.03));
    bubble(x, y + dy, w, h, false);
    noStroke();
    fill(INK, 255 * anim);
    drawLines(ls, x, y + dy);
  }

  // ---- AI のメッセージ（左にアイコン、上に名前、白い吹き出し） ----
  void drawAI(ArrayList<String> ls, float y, float anim, int mode) {
    float dy = (1 - anim) * g(0.15);
    drawAIIcon(g(0.75), y + dy + g(ICON_D) / 2, g(ICON_D), mode);
    fill(INK, 255 * anim);
    textFont(fSmall);
    textAlign(LEFT, TOP);
    text(AI_DISPLAY_NAME, g(AI_X) - g(0.05), y + dy);
    float by = y + dy + g(0.35);
    float w = textW(ls) + g(PAD_X) * 2, h = bubbleH(ls);
    fill(PAPER, 255 * anim);
    stroke(INK, 255 * anim);
    strokeWeight(g(0.03));
    bubble(g(AI_X), by, w, h, true);
    noStroke();
    fill(INK, 255 * anim);
    drawLines(ls, g(AI_X), by);
  }

  // ---- エラーのお知らせ（真ん中に灰色の小さな文字） ----
  void drawError(ArrayList<String> ls, float y) {
    fill(GRAY);
    textFont(fSmall);
    textAlign(CENTER, TOP);
    for (int j = 0; j < ls.size(); j++) text(ls.get(j), g(4.5), y + j * g(0.26));
  }

  void drawLines(ArrayList<String> ls, float x, float y) {
    textFont(fText);
    if (markOn) {   // 検索の印（文字より先に描く）
      color keep = g.fillColor;
      for (int j = 0; j < ls.size(); j++) markNo = search.mark(ls.get(j), x + g(PAD_X), y + g(PAD_Y) + j * g(LINE_H), g(LINE_H), markNo);
      fill(keep);
    }
    textAlign(LEFT, TOP);
    for (int j = 0; j < ls.size(); j++) text(ls.get(j), x + g(PAD_X), y + g(PAD_Y) + j * g(LINE_H) + g(0.02));
  }

  // しっぽ付きの吹き出し（しっぽは上の角。tailLeft = true で左、false で右）
  void bubble(float x, float y, float w, float h, boolean tailLeft) {
    float r = g(RADIUS), t = g(TAIL), drop = g(0.28);
    beginShape();
    if (tailLeft) {
      vertex(x - t, y);                                   // しっぽの先
      vertex(x + w - r, y);
      arcPoints(x + w - r, y + r, r, -HALF_PI, 0);        // 右上
      arcPoints(x + w - r, y + h - r, r, 0, HALF_PI);     // 右下
      arcPoints(x + r, y + h - r, r, HALF_PI, PI);        // 左下
      vertex(x, y + drop);
    } else {
      vertex(x + w + t, y);                               // しっぽの先
      vertex(x + w, y + drop);
      arcPoints(x + w - r, y + h - r, r, 0, HALF_PI);     // 右下
      arcPoints(x + r, y + h - r, r, HALF_PI, PI);        // 左下
      arcPoints(x + r, y + r, r, PI, PI + HALF_PI);       // 左上
    }
    endShape(CLOSE);
  }

  void arcPoints(float cx, float cy, float r, float a0, float a1) {
    for (int i = 0; i <= 8; i++) {
      float a = lerp(a0, a1, i / 8.0);
      vertex(cx + cos(a) * r, cy + sin(a) * r);
    }
  }

  // ---- AI のアイコン（性格ごとの画像 → 共通の画像 → 図形の顔 の順に使う） ----
  void drawAIIcon(float cx, float cy, float d, int mode) {
    PImage icon = (mode >= 0 && mode < modeIcons.length && modeIcons[mode] != null) ? modeIcons[mode] : null;
    if (icon != null) {
      imageMode(CENTER);
      image(icon, cx, cy, d, d);
      imageMode(CORNER);
      // 【Android】正方形の画像の、丸の外（四すみ）を背景の色の太い輪で隠す
      noFill();
      stroke(BG);
      strokeWeight(d * 0.26);
      ellipse(cx, cy, d * 1.26, d * 1.26);
      noStroke();
      if (AI_ICON_BORDER) {
        noFill();
        stroke(INK);
        strokeWeight(g(0.03));
        ellipse(cx, cy, d, d);
        noStroke();
      }
      return;
    }
    // 画像が無いとき：白い丸に「AI」と目
    stroke(INK);
    strokeWeight(g(0.03));
    fill(PAPER);
    ellipse(cx, cy, d, d);
    noStroke();
    fill(INK);
    textFont(fBold);
    textSize(d * 0.28);
    textAlign(CENTER, CENTER);
    text("AI", cx, cy - d * 0.2);
    ellipse(cx - d * 0.14, cy + d * 0.1, d * 0.06, d * 0.12);
    ellipse(cx + d * 0.14, cy + d * 0.1, d * 0.06, d * 0.12);
  }

  // ---- 下の丸い入力欄と紙飛行機 ----
  void drawInput() {
    float x = g(0.45), y = inputY(), w = g(8.1), h = g(1.05);
    rField.set(x, y, w - g(1.1), h);
    rSend.set(x + w - g(1.1), y, g(1.1), h);

    noStroke();
    fill(INK);
    rect(x + g(0.05), y + g(0.07), w, h, h / 2);   // 影
    fill(PAPER);
    stroke(INK);
    strokeWeight(g(0.025));
    rect(x, y, w, h, h / 2);
    noStroke();

    // 入力中の文字
    textFont(fText);
    textAlign(LEFT, CENTER);
    float tw = rField.w - g(0.55);
    String shown = input.replace("\n", " ");   // 改行は 1 行に並べて表示（メモから貼り付けたときなど）
    while (shown.length() > 0 && textWidth(shown) > tw) shown = shown.substring(1);
    boolean empty = input.length() == 0;
    fill(empty ? GRAY : INK);
    text(empty ? (asking ? "入力中…" : AI_DISPLAY_NAME + " へメッセージ") : shown, x + g(0.45), y + h / 2);
    if (rField.hit(mouseX, mouseY)) { setCursor(TEXT); shadeRect(x, y, rField.w, h, h / 2, 0, 0, h / 2); }

    // 紙飛行機
    boolean can = !ai.thinking && input.trim().length() > 0;
    boolean hs = rSend.hit(mouseX, mouseY) && can;
    if (hs) setCursor(HAND);
    drawPlane(rSend.x + rSend.w / 2 - g(0.1), y + h / 2, g(0.32), can ? (hs ? GREEN : INK) : GRAY);
    if (hs) shadeCircle(rSend.x + rSend.w / 2 - g(0.1), y + h / 2, g(0.85));
  }

  void drawPlane(float cx, float cy, float s, color c) {
    stroke(c);
    strokeWeight(g(0.03));
    strokeJoin(ROUND);
    noFill();
    // 外側の形
    beginShape();
    vertex(cx + s, cy - s * 0.75);         // 先
    vertex(cx - s, cy - s * 0.05);         // 左の羽
    vertex(cx - s * 0.3, cy + s * 0.2);
    vertex(cx - s * 0.05, cy + s * 0.85);  // 下の羽
    endShape(CLOSE);
    // 折り目
    line(cx - s * 0.3, cy + s * 0.2, cx + s, cy - s * 0.75);
    line(cx - s * 0.3, cy + s * 0.2, cx - s * 0.3, cy + s * 0.6);
    line(cx - s * 0.3, cy + s * 0.6, cx - s * 0.05, cy + s * 0.4);
    strokeJoin(MITER);
    noStroke();
  }

  // ---- APIキーが無いときの画面 ----
  void drawKeySetup() {
    drawAIIcon(g(4.5), g(4.3), g(1.6), ai.getMode());
    fill(INK); textFont(fBold); textAlign(CENTER, CENTER);
    text("最初に APIキーを設定してください", g(4.5), g(5.6));
    fill(GRAY); textFont(fSmall); textAlign(CENTER, TOP);
    text("AI には Google の Gemini を使います。\n"
      + "Google AI Studio で自分の APIキーを作って、\n"
      + "下のボタンから貼り付けてください。\n\n"
      + "キーはこのスマホのアプリの中にだけ保存され、\n"
      + "ほかのアプリからは読めません。", g(4.5), g(6.2));

    rKey.set(g(1.5), g(9.4), g(6), g(0.8));
    boolean h = rKey.hit(mouseX, mouseY) && !asking;
    if (h) setCursor(HAND);
    noStroke();
    fill(INK);
    rect(rKey.x + g(0.05), rKey.y + g(0.07), rKey.w, rKey.h, rKey.h / 2);
    fill(asking ? GRAY : (h ? lerpColor(GREEN, PAPER, 0.15) : GREEN));
    rect(rKey.x, rKey.y, rKey.w, rKey.h, rKey.h / 2);
    fill(PAPER); textFont(fBold); textAlign(CENTER, CENTER);
    text(asking ? "入力中…" : "APIキーを設定する", rKey.x + rKey.w / 2, rKey.y + rKey.h / 2 - g(0.0125));
    if (h) shadeRect(rKey.x, rKey.y, rKey.w, rKey.h, rKey.h / 2);
  }

  // ============================================================
  //  操作
  // ============================================================
  void mousePressed() {
    super.mousePressed();   // 左上の「＜」でハブへ
    if (screen != this || asking) return;
    // 右上の「⋮」：メニュー（開いているときは閉じる）
    if (rMenuBtn.hit(mouseX, mouseY)) {
      if (menuOpen || modeOpen) { menuOpen = false; modeOpen = false; }
      else menuOpen = true;
      return;
    }
    if (menuOpen) {   // 「性格」か「検索」を選ぶ
      for (int i = 0; i < menuRects.size(); i++) {
        if (!menuRects.get(i).hit(mouseX, mouseY)) continue;
        if (MENU[i].equals("性格")) modeOpen = true;    // 3 つの性格から選ぶ画面へ
        else if (MENU[i].equals("検索")) search.ask();
      }
      menuOpen = false;   // 選んだら（外をクリックしても）閉じる
      return;
    }
    if (modeOpen) {   // 性格を選ぶ
      for (int i = 0; i < modeRects.size(); i++) {
        if (modeRects.get(i).hit(mouseX, mouseY)) { ai.setMode(i); break; }
      }
      modeOpen = false;
      return;
    }
    if (ai.hasKey() && search.click()) return;   // 検索の帯（▲ ▼ ×）
    if (search.over()) return;
    if (!ai.hasKey()) {
      if (rKey.hit(mouseX, mouseY)) askKey();
      return;
    }
    if (rDown.w > 0 && dist(mouseX, mouseY, rDown.x + rDown.w / 2, rDown.y + rDown.h / 2) < rDown.w / 2) { autoScroll = true; return; }   // 一番下へ
    if (rReset.hit(mouseX, mouseY)) { ai.reset(); input = ""; return; }
    if (rSend.hit(mouseX, mouseY)) { sendInput(); return; }
    if (rField.hit(mouseX, mouseY)) { editWithDialog(); return; }
  }

  // 【Android】指でドラッグしてスクロール（ホイールの代わり）
  void mouseDragged() {
    if (!touchMoved || menuOpen || modeOpen || asking) return;
    scroll -= dragDY;
    autoScroll = false;
  }

  // 【Android】スマホの「戻る」：メニューが開いていれば閉じる。それ以外はハブへ
  void onBack() {
    if (menuOpen || modeOpen) { menuOpen = false; modeOpen = false; return; }
    if (search.active()) { search.clear(); return; }
    go(hubScreen);
  }

  void sendInput() {
    if (ai.thinking || input.trim().length() == 0) return;
    ai.send(input);
    input = "";
  }

  // 入力ウィンドウで入力欄の中身を書き換える（送信は紙飛行機か Enter で）
  void editWithDialog() {
    asking = true;
    final String init = input;
    new Thread(new Runnable() { public void run() {
      try {
        String t = askText(AI_DISPLAY_NAME + " へメッセージ", init);   // ChatAPI.pde の入力ウィンドウ
        if (t != null) input = t;
      } finally {
        asking = false;
      }
    }}).start();
  }

  // APIキーを入力してもらって保存する
  void askKey() {
    asking = true;
    new Thread(new Runnable() { public void run() {
      try {
        String k = askText("Gemini の APIキーを貼り付けてください", "");
        if (k != null) ai.saveKey(k.replace("\n", "").replace("\r", ""));
      } finally {
        asking = false;
      }
    }}).start();
  }
}

// 画像を真ん中で正方形に切り取り、d × d に縮める
// 【Android】PGraphics の mask() で丸く切り抜くとアイコンが出ないことがあるので、正方形のまま返す
//            （丸く見せるのは drawAIIcon の「背景の色の輪」）
PImage makeRoundIcon(PImage src, int d) {
  int s = min(src.width, src.height);
  PImage sq = (src.width == src.height) ? src.get() : src.get((src.width - s) / 2, (src.height - s) / 2, s, s);
  if (sq.width > d) sq.resize(d, d);
  return sq;
}
