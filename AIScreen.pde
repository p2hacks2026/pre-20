/**
 * ============================================================
 *  AIScreen.pde ― AI と壁打ちする画面（機能は AIAPI.pde）
 * ============================================================
 *  ・★ 見た目はここで自由に作り替えてください。機能は ai.〇〇 を呼ぶだけで動きます
 *  ・上：緑のバーと「＜」（ハブへ戻る）。会話があるときは右に「リセット」
 *  ・自分のメッセージ：右側の薄い緑の吹き出し
 *  ・AI のメッセージ：左にアイコン、上に名前、白い吹き出し
 *  ・下：丸い入力欄と紙飛行機（送信）
 *      【Android】入力欄をタップすると入力ウィンドウが開く → 紙飛行機で送信
 *      会話は指でドラッグしてスクロール。スマホの「戻る」でハブへ
 *
 *  ★ AI のアイコン画像
 *    data フォルダに「icon_AI_chat.png」を置くと、それを丸く切り抜いて表示します
 *    （.jpg / .jpeg でもOK。正方形の画像がおすすめ。名前は下の AI_ICON_FILE で変えられます）
 *    画像が無いときは、Processing の図形で描いた顔を表示します
 * ============================================================
 */

// ===================== ★ 見た目の設定 =====================
final String  AI_DISPLAY_NAME = "AI";             // 吹き出しの上に出す AI の名前
final String  AI_ICON_FILE    = "icon_AI_chat";   // data フォルダのアイコン画像の名前（拡張子なし）
final boolean AI_ICON_BORDER  = true;             // アイコンのまわりに黒い枠を付けるなら true
// ===========================================================

class AIScreen extends FeatureScreen {
  volatile String input = "";
  float scroll = 0;
  int seenVersion = -1;
  volatile boolean asking = false;   // 入力ウィンドウを出している間
  Rect rField = new Rect(), rSend = new Rect(), rReset = new Rect(), rKey = new Rect();

  // 色
  final color BG        = lerpColor(GREEN, PAPER, 0.88);   // 背景（とても薄い緑）
  final color MINE_FILL = lerpColor(GREEN, PAPER, 0.62);   // 自分の吹き出し

  // 大きさ（マス）
  final float HEADER_H = 1.4;     // 上の緑のバーの高さ
  final float LINE_H = 0.3;       // 1 行の高さ
  final float PAD_X = 0.3, PAD_Y = 0.22;   // 吹き出しの内側の余白
  final float RADIUS = 0.35;      // 吹き出しの角の丸み
  final float TAIL = 0.35;        // 吹き出しのしっぽの長さ
  final float GAP = 0.45;         // メッセージどうしの間隔
  final float ICON_D = 1.0;       // AI アイコンの直径
  final float AI_X = 1.75;        // AI の吹き出しの左端
  final float MINE_RIGHT = 8.3;   // 自分の吹き出しの右端
  final float TEXT_MAX = 5.4;     // 吹き出しの中の文字の最大幅

  PImage aiIcon = null;           // 丸く切り抜いたアイコン
  boolean iconTried = false;

  AIScreen() { super("AI", ""); }

  void enter() {
    seenVersion = -1;   // 開いたら一番下へ
  }

  // アイコン画像を読み込む（最初に表示するときに 1 回だけ）
  // 【Android】2 つの方法を順に試す
  //   1. ハブのボタンの画像と同じ loadImage で読み込み、真ん中を正方形に切り取る（丸の外は描くときに隠す）
  //   2. だめなら、Android の機能で直接読み込んで丸く切り抜く
  String iconStatus = "";        // 読み込めたかどうか（画面の下に小さく表示）
  boolean iconIsRound = false;   // 2 の方法で、すでに丸く切り抜いてあれば true

  void loadIcon() {
    if (iconTried) return;
    iconTried = true;
    try {
      PImage src = loadIfExists(AI_ICON_FILE);   // メインタブの関数（ハブのアイコンと同じ読み込み方）
      if (src != null && src.width > 0) {
        int s = min(src.width, src.height);
        aiIcon = (src.width == src.height) ? src : src.get((src.width - s) / 2, (src.height - s) / 2, s, s);
        iconIsRound = false;
        iconStatus = "アイコン：読み込みました（方法1）";
        return;
      }
    } catch (Throwable e) {
      iconStatus = "アイコン：方法1でエラー " + e;
    }
    aiIcon = loadRoundIconAndroid(AI_ICON_FILE, max(16, round(g(ICON_D) * 2)));
    if (aiIcon != null) {
      iconIsRound = true;
      iconStatus = "アイコン：読み込みました（方法2）";
    } else if (iconStatus.length() == 0) {
      iconStatus = "アイコン：data フォルダの " + AI_ICON_FILE + ".png を読み込めませんでした";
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
  }

  // 上の緑のバー（＜ ／ リセット）
  void drawHeader() {
    noStroke();
    fill(GREEN);
    rect(0, 0, width, g(HEADER_H));

    rBack.set(0, 0, g(1.4), g(HEADER_H));
    boolean hb = rBack.hit(mouseX, mouseY);
    if (hb) setCursor(HAND);
    stroke(PAPER);
    strokeWeight(g(0.06));
    float bx = g(0.4) - (hb ? g(0.05) : 0), cy = g(HEADER_H) / 2;
    line(bx + g(0.38), cy - g(0.38), bx, cy);
    line(bx, cy, bx + g(0.38), cy + g(0.38));
    noStroke();

    rReset.set(0, 0, 0, 0);
    if (!ai.hasKey() || ai.getMessages().isEmpty()) return;
    rReset.set(g(7), 0, g(2), g(HEADER_H));
    boolean h = rReset.hit(mouseX, mouseY);
    if (h) setCursor(HAND);
    textFont(fSmall);
    textAlign(RIGHT, CENTER);
    fill(PAPER, h ? 255 : 200);
    text("リセット", g(8.7), cy);
  }

  void drawBody() {
    if (!ai.hasKey()) { drawKeySetup(); return; }

    ArrayList<AIMessage> msgs = ai.getMessages();
    float top = g(HEADER_H), bottom = listBottom();

    // 何もないとき
    if (msgs.isEmpty() && !ai.thinking) {
      drawAIIcon(g(4.5), g(6.2), g(1.6));
      fill(INK); textFont(fBold); textAlign(CENTER, CENTER);
      text(AI_DISPLAY_NAME + " と壁打ちしよう", g(4.5), g(7.55));
      fill(GRAY); textFont(fSmall);
      text("気になったこと・驚いたこと・悩みを送ると\n考えを整理して、質問を返してくれます", g(4.5), g(8.35));
    }

    // 折り返しと高さの計算
    textFont(fText);
    ArrayList<ArrayList<String>> wrapped = new ArrayList<ArrayList<String>>();
    float total = g(0.35);
    for (AIMessage m : msgs) {
      ArrayList<String> ls = wrapLines(m.text, g(TEXT_MAX));
      wrapped.add(ls);
      total += blockHeight(m, ls);
    }
    ArrayList<String> thinkingLines = new ArrayList<String>();
    thinkingLines.add("考え中" + dots());
    if (ai.thinking) total += g(0.35) + bubbleH(thinkingLines) + g(GAP);
    float maxScroll = max(0, total - (bottom - top));
    if (ai.version != seenVersion) { scroll = maxScroll; seenVersion = ai.version; }   // 新しい会話で一番下へ
    scroll = constrain(scroll, 0, maxScroll);

    // 会話（【Android】clip() は使わず、はみ出した分はあとで上のバーと下の背景で隠す）
    float y = top + g(0.35) - scroll;
    for (int i = 0; i < msgs.size(); i++) {
      AIMessage m = msgs.get(i);
      ArrayList<String> ls = wrapped.get(i);
      float bh = blockHeight(m, ls);
      if (y < bottom && y + bh > top) {   // 見えている分だけ描く
        m.anim = min(1, m.anim + 0.12);
        if (m.error) drawError(ls, y);
        else if (m.mine) drawMine(ls, y, m.anim);
        else drawAI(ls, y, m.anim);
      }
      y += bh;
    }
    if (ai.thinking) drawAI(thinkingLines, y, 1);

    noStroke();
    fill(BG);
    rect(0, bottom, width, height - bottom);   // 一覧の下にはみ出した分を隠す
    drawInput();
  }

  // 【Android】縦長のスマホでも入力欄が画面の下端に来るよう、height から決める
  float listBottom() { return height - g(1.7); }   // 会話の一覧の下端
  float inputY()     { return height - g(1.4); }   // 入力欄の上端

  // 【Android】指でドラッグしてスクロール
  void mouseDragged() {
    if (touchMoved) scroll -= dragDY;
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
  void drawAI(ArrayList<String> ls, float y, float anim) {
    float dy = (1 - anim) * g(0.15);
    drawAIIcon(g(0.75), y + dy + g(ICON_D) / 2, g(ICON_D));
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

  // ---- AI のアイコン（画像があれば画像、無ければ図形の顔） ----
  void drawAIIcon(float cx, float cy, float d) {
    if (aiIcon != null) {
      imageMode(CENTER);
      image(aiIcon, cx, cy, d, d);
      imageMode(CORNER);
      if (!iconIsRound) {
        // 正方形の画像の、丸の外（四すみ）を背景の色の太い輪で隠す
        noFill();
        stroke(BG);
        strokeWeight(d * 0.26);
        ellipse(cx, cy, d * 1.26, d * 1.26);
        noStroke();
      }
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
    String shown = input;
    while (shown.length() > 0 && textWidth(shown) > tw) shown = shown.substring(1);
    boolean empty = input.length() == 0;
    fill(empty ? GRAY : INK);
    text(empty ? (asking ? "入力中…" : "タップして入力") : shown, x + g(0.45), y + h / 2);

    // 紙飛行機
    boolean can = !ai.thinking && input.trim().length() > 0;
    boolean hs = rSend.hit(mouseX, mouseY) && can;
    if (hs) setCursor(HAND);
    drawPlane(rSend.x + rSend.w / 2 - g(0.1), y + h / 2, g(0.32), can ? (hs ? GREEN : INK) : GRAY);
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
    drawAIIcon(g(4.5), g(4.3), g(1.6));
    fill(INK); textFont(fBold); textAlign(CENTER, CENTER);
    text("最初に APIキーを設定してください", g(4.5), g(5.6));
    fill(GRAY); textFont(fSmall); textAlign(CENTER, TOP);
    text("AI には Google の Gemini を使います。\n"
      + "Google AI Studio で自分の APIキーを作って、\n"
      + "下のボタンから貼り付けてください。\n\n"
      + "キーはこのスマホのアプリの中にだけ保存されます。", g(4.5), g(6.2));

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
  }

  // ============================================================
  //  操作
  // ============================================================
  // 【Android】タップ（指を離したときに呼ばれる）
  void mousePressed() {
    super.mousePressed();   // 左上の「＜」でハブへ
    if (screen != this || asking) return;
    if (!ai.hasKey()) {
      if (rKey.hit(mouseX, mouseY)) askKey();
      return;
    }
    if (rReset.hit(mouseX, mouseY)) { ai.reset(); input = ""; return; }
    if (rSend.hit(mouseX, mouseY)) { sendInput(); return; }
    if (rField.hit(mouseX, mouseY)) { editWithDialog(); return; }
  }

  void sendInput() {
    if (ai.thinking || input.trim().length() == 0) return;
    ai.send(input);
    input = "";
  }

  // 入力ウィンドウで入力欄の中身を書き換える（送信は紙飛行機で）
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

// 【Android】data フォルダ（アプリの中の assets）から画像を探して、真ん中を正方形に切り取り、直径 d の丸に切り抜く
//  ・名前の大文字・小文字は区別しない（icon_ai_chat.PNG でも見つかる）
//  ・.png / .jpg / .jpeg / .webp に対応
//  ・大きな写真でも落ちないよう、縮めて読み込む
PImage loadRoundIconAndroid(String base, int d) {
  try {
    android.content.res.AssetManager am = getActivity().getAssets();
    String found = null;
    for (String a : am.list("")) {
      String low = a.toLowerCase();
      if (low.startsWith(base.toLowerCase() + ".")
        && (low.endsWith(".png") || low.endsWith(".jpg") || low.endsWith(".jpeg") || low.endsWith(".webp"))) {
        found = a;
        break;
      }
    }
    if (found == null) return null;

    // まず大きさだけ調べて、必要なら縮めて読み込む
    android.graphics.BitmapFactory.Options o = new android.graphics.BitmapFactory.Options();
    o.inJustDecodeBounds = true;
    java.io.InputStream in = am.open(found);
    android.graphics.BitmapFactory.decodeStream(in, null, o);
    in.close();
    if (o.outWidth <= 0 || o.outHeight <= 0) return null;
    int sample = 1;
    while (min(o.outWidth, o.outHeight) / (sample * 2) >= d) sample *= 2;
    android.graphics.BitmapFactory.Options o2 = new android.graphics.BitmapFactory.Options();
    o2.inSampleSize = sample;
    in = am.open(found);
    android.graphics.Bitmap src = android.graphics.BitmapFactory.decodeStream(in, null, o2);
    in.close();
    if (src == null) return null;

    // 真ん中を正方形に切り取って、d × d にする
    int s = min(src.getWidth(), src.getHeight());
    android.graphics.Bitmap sqB = android.graphics.Bitmap.createBitmap(src, (src.getWidth() - s) / 2, (src.getHeight() - s) / 2, s, s);
    android.graphics.Bitmap scaled = android.graphics.Bitmap.createScaledBitmap(sqB, d, d, true);
    int[] px = new int[d * d];
    scaled.getPixels(px, 0, d, 0, 0, d, d);

    // 丸の外を透明にする（ふちは少しだけ透明にして、なめらかに）
    PImage out = createImage(d, d, ARGB);
    out.loadPixels();
    float r = d / 2.0;
    for (int y = 0; y < d; y++) {
      for (int x = 0; x < d; x++) {
        float dist = sqrt(sq(x + 0.5 - r) + sq(y + 0.5 - r));
        float a = constrain(r - dist, 0, 1);
        int c = px[y * d + x];
        int alpha = round(((c >>> 24) & 0xFF) * a);
        out.pixels[y * d + x] = (alpha << 24) | (c & 0xFFFFFF);
      }
    }
    out.updatePixels();
    return out;
  } catch (Throwable e) {
    println("AIアイコン：読み込みでエラー " + e);
    return null;
  }
}
