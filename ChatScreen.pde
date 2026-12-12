/**
 * ============================================================
 *  ChatScreen.pde ― チャット画面の「見た目と操作」だけのタブ（機能は ChatAPI.pde）
 * ============================================================
 */

// ------------------------------------------------------------
//  チャット画面（メンバー全員で 1 つの部屋）
//  ・相手のメッセージをタップすると「！」のリアクション（もう一度タップで取り消し）
//  ・投稿の画像をタップすると拡大表示（もう一度タップか「戻る」で閉じる）
//  ・下の入力欄をタップすると入力ウィンドウ。入力した文字は入力欄に入るだけで、
//    紙飛行機（data/icon_send.png）を押したときに送信される
//  ・右上の「⋮」：メニュー（検索）。検索した文字に印が付き、▲▼ で次・前へ移動できる（SearchUI.pde）
//  【Android】一覧は指でドラッグしてスクロール。入力欄・一覧の下端は画面の下端に合わせる
//            スマホの「戻る」：拡大表示・メニュー・検索 → 閉じる／それ以外 → ハブへ
//  機能はすべて ChatAPI.pde の chat.〇〇 を呼ぶだけで動きます
// ------------------------------------------------------------
class ChatScreen extends FeatureScreen {
  volatile String input = "";          // 入力欄の文字（まだ送っていないもの）
  volatile boolean dialogOpen = false; // 入力ウィンドウが開いている間は true
  float scroll = 0;
  int seenVersion = -1;
  Rect rField = new Rect(), rSend = new Rect();
  ArrayList<Rect> hitRects = new ArrayList<Rect>();              // 相手の吹き出し（クリックで「！」）
  ArrayList<ChatMessage> hitMsgs = new ArrayList<ChatMessage>();
  HashMap<Long, Integer> popAt = new HashMap<Long, Integer>();   // 「！」を押した時刻（弾む演出用）
  float maxScroll = 0;
  boolean atBottom = true;      // 一番下まで見ているか
  float lastScroll = 0;         // 前のフレームのスクロール位置（自分で動かしたかを見分ける）
  boolean autoScroll = false;   // 「一番下へ」ボタンで、なめらかに下へ動かしている途中
  boolean newBelow = false;     // 下に、まだ見ていない新しいメッセージがある
  Rect rDown = new Rect();      // 一番下へのボタン
  ArrayList<Rect> imgRects = new ArrayList<Rect>();              // 投稿の画像（クリックで拡大）
  ArrayList<ChatMessage> imgMsgs = new ArrayList<ChatMessage>();
  PImage viewerImg = null;                                       // 拡大表示している画像
  PFont fMsg, fName, fInfo;
  color bgColor, mineColor;
  boolean menuOpen = false;                                      // 右上の「⋮」メニューが開いているか
  Rect rMenuBtn = new Rect();
  ArrayList<Rect> menuRects = new ArrayList<Rect>();
  final String[] MENU = {"検索"};
  TextSearch search = new TextSearch();                          // 文字検索（SearchUI.pde）

  ChatScreen() {
    super("チャット", "");
    String base = pickFont();
    fMsg  = createFont(base, g(0.38), true);   // 本文
    fName = createFont(base, g(0.3), true);    // 名前・「！」の数
    fInfo = createFont(base, g(0.24), true);   // 時刻・既読
    bgColor   = lerpColor(GREEN, PAPER, 0.9);
    mineColor = lerpColor(GREEN, PAPER, 0.3);
  }

  void enter() {
    chat.enterRoom();      // 部屋に入る（開いている間は自動で既読）
    seenVersion = -1;      // 開いたら一番下へ
    autoScroll = false;
    newBelow = false;
    menuOpen = false;
  }

  void leave() {
    chat.leaveRoom();      // 部屋から出る
    viewerImg = null;
  }

  void draw() {
    background(bgColor);
    drawBody();
    drawHeader();          // メッセージが上に流れても隠れるよう、バーは最後に描く
    search.drawBanner(g(1));                       // 検索中は上のバーの下に帯
    if (menuOpen) menuRects = drawDropMenu(MENU, g(1));
    if (viewerImg != null) drawViewer();
  }

  // 投稿の画像のぶんの高さ（画像がまだ無ければ 0）
  float imageH(ChatMessage m, ArrayList<String> ls) {
    return m.thumb == null ? 0 : m.thumb.height + (ls.size() > 0 ? g(0.15) : 0);
  }

  // 画像の拡大表示（クリックで閉じる）
  void drawViewer() {
    noStroke();
    fill(0, 210);
    rect(0, 0, width, height);
    float sc = min(g(8.6) / viewerImg.width, (height - g(1.5)) / viewerImg.height);   // 【Android】縦長の画面に合わせる
    float w = viewerImg.width * sc, h = viewerImg.height * sc;
    image(viewerImg, (width - w) / 2, (height - h) / 2, w, h);
    fill(PAPER);
    textFont(fInfo);
    textAlign(CENTER, CENTER);
    text("タップで閉じる", width / 2, height - g(0.35));
    setCursor(HAND);
  }

  // 上の緑のバー（＜ で戻る ／ 右端に ⋮）
  void drawHeader() {
    noStroke();
    fill(GREEN);
    rect(0, 0, width, g(1));
    rBack.set(0, 0, g(1.2), g(1));
    boolean hb = rBack.hit(mouseX, mouseY);
    if (hb) setCursor(HAND);
    stroke(PAPER);
    strokeWeight(g(0.06));
    float bx = g(0.3) - (hb ? g(0.04) : 0);   // 「＜」はバーの縦の中央（0.5マス）にそろえる
    line(bx + g(0.4), g(0.2), bx, g(0.5));
    line(bx, g(0.5), bx + g(0.4), g(0.8));
    noStroke();
    if (hb) shadeCircle(g(0.5), g(0.5), g(0.8));
    fill(PAPER);
    textFont(fName);
    textAlign(CENTER, CENTER);
    text("チャット（" + chat.memberCount() + "人）", g(4.5), g(0.48));
    rMenuBtn.set(g(8), 0, g(1), g(1));
    drawMenuButton(rMenuBtn, menuOpen, g(0.5));
  }

  void drawBody() {
    ArrayList<ChatMessage> msgs = chat.getMessages();
    float top = g(1), bottom = listBottom(); // メッセージを並べる範囲（【Android】下は画面の下端から）
    float maxW = g(5.2);                     // 吹き出しの最大幅
    float padX = g(0.3), padV = g(0.22);     // 吹き出しの内側の余白
    float lineH = g(0.52);                   // 1 行の高さ
    float headH = g(0.6);                    // 相手のメッセージの上の段（アイコンと名前）
    float gap = g(0.5);                      // メッセージどうしの間隔
    float reactH = g(0.7);                   // 「！」の札の段

    if (msgs.isEmpty()) {
      fill(GRAY); textFont(fName); textAlign(CENTER, CENTER);
      String t = chat.loading ? "読み込み中…" : (chat.lastError.length() > 0 ? chat.lastError : "最初のメッセージを送ってみましょう");
      text(t, g(0.5), top, g(8), bottom - top);
    }

    // 1) 高さの計算
    textFont(fMsg);
    ArrayList<ArrayList<String>> wrapped = new ArrayList<ArrayList<String>>();
    float[] blockH = new float[msgs.size()];
    int[] found = new int[msgs.size()];      // メッセージごとの、検索で見つかった数
    search.begin();
    float total = g(0.4);
    for (int i = 0; i < msgs.size(); i++) {
      ChatMessage m = msgs.get(i);
      ArrayList<String> ls = (m.imageOnly && m.thumb != null) ? new ArrayList<String>() : wrapLines(m.body, maxW - padX * 2);   // 画像が出たら「（画像の投稿）」は消す
      wrapped.add(ls);
      // 検索：見つかった行の高さ（一覧の一番上から）を覚えておく
      float lineTop = total + (m.mine ? 0 : headH) + padV + imageH(m, ls);
      for (int j = 0; j < ls.size(); j++) {
        int c = search.countIn(ls.get(j));
        for (int k = 0; k < c; k++) search.add(lineTop + j * lineH);
        found[i] += c;
      }
      blockH[i] = (m.mine ? 0 : headH) + ls.size() * lineH + imageH(m, ls) + padV * 2 + (chat.reactionCount(m) > 0 ? reactH : 0) + gap;
      total += blockH[i];
    }
    search.finish();
    maxScroll = max(0, total - (bottom - top));
    // 前のフレームで一番下にいて、そのあとホイールなどで動かしていなければ「一番下に付いている」
    // （ここで atBottom だけを見ると、上にスクロールしてもすぐ一番下に戻されてしまう）
    boolean stuck = atBottom && scroll == lastScroll;
    if (stuck && !autoScroll) scroll = maxScroll;   // 一番下を見ていたら、画像で高さが増えても一番下のまま
    if (chat.version != seenVersion) {
      // 新しいメッセージ：開いたとき・一番下を見ていたとき・自分が送ったときだけ一番下へ
      boolean mineLast = !msgs.isEmpty() && msgs.get(msgs.size() - 1).mine;
      if (seenVersion == -1 || stuck || mineLast) scroll = maxScroll;
      else newBelow = true;   // 上を読んでいる途中なら動かさず、ボタンで知らせる
      seenVersion = chat.version;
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

    // 2) 描く
    hitRects.clear();
    hitMsgs.clear();
    imgRects.clear();
    imgMsgs.clear();
    boolean mouseIn = mouseY > top && mouseY < bottom && !menuOpen && !search.over() && !touchMoved;   // 【Android】スクロール中は透かしを出さない
    // 【Android】clip() は使わない（上はあとで描くバー、下は背景の色で隠す）
    float y = top + g(0.4) - scroll;
    int markNo = 0;                          // 検索：これまでに印を付けた数
    for (int i = 0; i < msgs.size(); i++) {
      ChatMessage m = msgs.get(i);
      if (y > bottom || y + blockH[i] < top) { y += blockH[i]; markNo += found[i]; continue; }   // 画面の外は描かない
      ArrayList<String> ls = wrapped.get(i);
      if (m.imagePath != null) loadChatImage(m, maxW - padX * 2, g(4));   // 画像を用意（保存済みならダウンロードしない）
      textFont(fMsg);
      float tw = 0;
      for (String l : ls) tw = max(tw, textWidth(l));
      if (m.thumb != null) tw = max(tw, m.thumb.width);
      float imgOff = imageH(m, ls);
      float bw = tw + padX * 2, bh = ls.size() * lineH + imgOff + padV * 2;
      float bx, by;
      if (m.mine) {
        bx = g(8.4) - bw;   // 自分：右寄せ
        by = y;
      } else {
        // 相手：左にアイコン、その右に名前
        drawAvatar(g(0.6), y + g(0.4), g(0.8));
        fill(INK); textFont(fName); textAlign(LEFT, CENTER);
        text(fitText(chat.nameOf(m), g(6.5)), g(1.6), y + g(0.3));
        bx = g(1.55);
        by = y + headH;
      }

      boolean hover = !m.mine && mouseIn && mouseX >= bx && mouseX <= bx + bw && mouseY >= by && mouseY <= by + bh && !overDown();
      if (hover) setCursor(HAND);
      drawBubble(bx, by, bw, bh, m.mine, m.mine ? mineColor : PAPER);
      // 投稿の画像（吹き出しの中の上。クリックで拡大）
      if (m.thumb != null) {
        image(m.thumb, bx + padX, by + padV);
        float iy0 = max(by + padV, top), iy1 = min(by + padV + m.thumb.height, bottom);
        if (iy1 > iy0) {
          Rect ir = new Rect().set(bx + padX, iy0, m.thumb.width, iy1 - iy0);
          imgRects.add(ir);
          imgMsgs.add(m);
          if (mouseIn && ir.hit(mouseX, mouseY) && !overDown()) setCursor(HAND);
        }
      }
      textFont(fMsg);
      for (int j = 0; j < ls.size(); j++) markNo = search.mark(ls.get(j), bx + padX, by + padV + imgOff + j * lineH, lineH, markNo);   // 検索の印
      fill(INK); textAlign(LEFT, TOP);
      for (int j = 0; j < ls.size(); j++) text(ls.get(j), bx + padX, by + padV + imgOff + j * lineH + g(0.04));
      if (hover) shadeRect(bx, by, bw, bh, min(g(0.35), bh / 2));

      // 時刻と既読（吹き出しの横）
      fill(GRAY); textFont(fInfo);
      String info = m.time;
      if (m.mine) { int rd = chat.readCount(m); if (rd > 0) info = "既読 " + rd + "\n" + m.time; }
      textAlign(m.mine ? RIGHT : LEFT, BOTTOM);
      text(info, m.mine ? bx - g(0.15) : bx + bw + g(0.15), by + bh);

      // 「！」の札（吹き出しの下）
      int rc = chat.reactionCount(m);
      Rect pill = null;
      if (rc > 0) pill = drawReaction(bx, by + bh + g(0.15), rc, chat.reactedByMe(m), popScale(m));

      // 相手のメッセージはクリックで「！」（札をクリックしても同じ）
      if (!m.mine) {
        addHit(bx, by, bw, bh, top, bottom, m);
        if (pill != null) {
          addHit(pill.x, pill.y, pill.w, pill.h, top, bottom, m);
          if (mouseIn && pill.hit(mouseX, mouseY) && !overDown()) { setCursor(HAND); shadeRect(pill.x, pill.y, pill.w, pill.h, g(0.15)); }
        }
      }
      y += blockH[i];
    }
    noStroke();
    fill(bgColor);
    rect(0, bottom, width, height - bottom);   // 【Android】一覧の下にはみ出した分を隠す

    // 一番下ではないとき：右下に「一番下へ」のボタン
    rDown.set(0, 0, 0, 0);
    if (!atBottom) rDown = drawScrollDownButton(g(8.0), bottom - g(0.65), newBelow);

    drawInputBar();

    // リアクションのエラー
    if (millis() - chat.reactErrorAt < 3500) {
      textFont(fInfo);
      String e = chat.reactError;
      float w = min(g(8.4), textWidth(e) + g(0.5)), h = g(0.5);
      noStroke(); fill(INK, 220);
      float ty = height - g(2.4);   // 【Android】画面の下端から
      rect((width - w) / 2, ty, w, h, h / 2);
      fill(PAPER); textAlign(CENTER, CENTER);
      text(fitText(e, w - g(0.3)), width / 2, ty + h / 2);
    }
  }

  // クリック判定（見えている部分だけ）
  void addHit(float x, float y, float w, float h, float top, float bottom, ChatMessage m) {
    float y0 = max(y, top), y1 = min(y + h, bottom);
    if (y1 <= y0) return;
    hitRects.add(new Rect().set(x, y0, w, y1 - y0));
    hitMsgs.add(m);
  }

  // 【Android】画面の下端から決める位置（スマホは 9:16 より縦長のことが多いため）
  float listBottom() { return height - g(1.7); }   // メッセージの一覧の下端

  // 下の白い入力欄と紙飛行機
  void drawInputBar() {
    float fx = g(0.5), fy = height - g(1.45), fw = g(8.05), fh = g(1.2);   // 【Android】画面の下端から
    noStroke();
    fill(INK);
    rect(fx + g(0.06), fy + g(0.06), fw, fh, fh / 2);   // 影
    fill(PAPER);
    rect(fx, fy, fw, fh, fh / 2);
    rSend.set(fx + fw - g(1.4), fy, g(1.4), fh);
    rField.set(fx, fy, fw - g(1.4), fh);
    if (rField.hit(mouseX, mouseY)) { setCursor(HAND); shadeRect(rField.x, rField.y, rField.w, rField.h, fh / 2, 0, 0, fh / 2); }

    textFont(fMsg);
    textAlign(LEFT, CENTER);
    String shown = input.replace("\n", " ");   // 改行は 1 行に並べて表示
    while (shown.length() > 0 && textWidth(shown) > rField.w - g(0.8)) shown = shown.substring(1);
    fill(input.length() == 0 ? GRAY : INK);
    text(input.length() == 0 ? "メッセージを入力" : shown, fx + g(0.5), fy + fh / 2 - g(0.02));

    // 紙飛行機（送れる文字がないときと送信中は薄くする）
    boolean ready = input.trim().length() > 0 && !chat.sending;
    boolean hs = rSend.hit(mouseX, mouseY);
    if (hs && ready) setCursor(HAND);
    float px = fx + fw - g(0.75), py = fy + fh / 2;
    if (sendImg != null) {
      float sz = g(0.8) * (hs && ready ? 1.1 : 1);
      float sc = min(sz / sendImg.width, sz / sendImg.height);
      imageMode(CENTER);
      tint(255, ready ? 255 : 90);
      image(sendImg, px, py, sendImg.width * sc, sendImg.height * sc);
      noTint();
      imageMode(CORNER);
    } else {
      drawPlane(px, py, g(0.42), ready ? (hs ? GREEN : INK) : GRAY);   // 画像がないときは図形で描く
    }
    if (hs && ready) shadeCircle(px, py, g(0.95));
  }

  // 吹き出し（自分は右上、相手は左上にしっぽ。右下に黒い影）
  void drawBubble(float x, float y, float w, float h, boolean mine, color c) {
    float r = min(g(0.35), h / 2), sh = g(0.05);
    float[] t = mine
      ? new float[]{ x + w - g(0.3), y + g(0.12), x + w + g(0.4), y + g(0.3), x + w - g(0.1), y + g(0.55) }
      : new float[]{ x + g(0.3), y + g(0.12), x - g(0.3), y + g(0.25), x + g(0.1), y + g(0.5) };
    noStroke();
    fill(INK);
    rect(x + sh, y + sh, w, h, r);
    triangle(t[0] + sh, t[1] + sh, t[2] + sh, t[3] + sh, t[4] + sh, t[5] + sh);
    fill(c);
    rect(x, y, w, h, r);
    triangle(t[0], t[1], t[2], t[3], t[4], t[5]);
  }

  // 相手のアイコン（丸の中に人のシルエット）
  void drawAvatar(float cx, float cy, float d) {
    noStroke();
    fill(INK);
    ellipse(cx + g(0.04), cy + g(0.04), d, d);
    fill(PAPER);
    stroke(INK);
    strokeWeight(g(0.03));
    ellipse(cx, cy, d, d);
    noFill();
    ellipse(cx, cy - d * 0.12, d * 0.3, d * 0.3);
    arc(cx, cy + d * 0.38, d * 0.55, d * 0.6, PI, TWO_PI);
    noStroke();
  }

  // 「！」の札。自分が付けていると緑っぽくなる。sc は弾む大きさ
  Rect drawReaction(float x, float y, int n, boolean byMe, float sc) {
    // 自分が付けている：薄い緑＋緑の枠／付けていない：白＋黒の枠。「！」の画像はどちらも同じ（data/icon_bang.png）
    PImage icon = bangImg;
    float h = g(0.55), iconH = g(0.4);
    float iconW = icon != null ? icon.width * iconH / icon.height : 0;
    textFont(fName);
    String num = str(n);
    String label = icon != null ? num : "！" + num;   // 画像がないときは文字の「！」
    float gap = icon != null ? g(0.1) : 0;
    float w = iconW + gap + textWidth(label) + g(0.4);
    pushMatrix();
    translate(x + w / 2, y + h / 2);
    scale(sc);
    fill(byMe ? lerpColor(GREEN, PAPER, 0.55) : PAPER);
    stroke(byMe ? GREEN : INK);
    strokeWeight(g(0.025));
    rect(-w / 2, -h / 2, w, h, g(0.15));
    noStroke();
    float left = -w / 2 + g(0.2);
    if (icon != null) image(icon, left, -iconH / 2, iconW, iconH);
    fill(INK);
    textAlign(LEFT, CENTER);
    text(label, left + iconW + gap, -g(0.02));
    popMatrix();
    return new Rect().set(x, y, w, h);
  }

  // 「！」を押した直後は札が少し弾む
  float popScale(ChatMessage m) {
    Integer t = popAt.get(m.id);
    if (t == null) return 1;
    float k = (millis() - t) / 250.0;
    return k >= 1 ? 1 : 1 + 0.35 * sin(k * PI);
  }

  // 紙飛行機（送信）
  void drawPlane(float cx, float cy, float s, color c) {
    noFill();
    stroke(c);
    strokeWeight(g(0.035));
    beginShape();
    vertex(cx - s, cy - s * 0.05);
    vertex(cx + s, cy - s * 0.7);
    vertex(cx + s * 0.2, cy + s * 0.75);
    vertex(cx - s * 0.15, cy + s * 0.15);
    endShape(CLOSE);
    line(cx - s * 0.15, cy + s * 0.15, cx + s, cy - s * 0.7);
    line(cx - s * 0.15, cy + s * 0.15, cx - s * 0.15, cy + s * 0.6);
    noStroke();
  }

  void mousePressed() {
    if (viewerImg != null) { viewerImg = null; return; }   // 拡大表示中はタップで閉じる
    super.mousePressed();   // 左上の「＜」でハブへ
    if (screen != this) return;
    // 右上の「⋮」：メニュー
    if (rMenuBtn.hit(mouseX, mouseY)) { menuOpen = !menuOpen; return; }
    if (menuOpen) {
      for (int i = 0; i < menuRects.size(); i++) {
        if (menuRects.get(i).hit(mouseX, mouseY) && MENU[i].equals("検索")) search.ask();
      }
      menuOpen = false;   // 選んだら（外をクリックしても）閉じる
      return;
    }
    if (search.click()) return;              // 検索の帯（▲ ▼ ×）
    if (search.over()) return;
    if (overDown()) { autoScroll = true; return; }   // 一番下へ
    if (rSend.hit(mouseX, mouseY)) { sendInput(); return; }
    if (rField.hit(mouseX, mouseY)) { editWithDialog(); return; }
    for (int i = 0; i < imgRects.size(); i++) {   // 画像をクリックすると拡大
      if (imgRects.get(i).hit(mouseX, mouseY) && imgMsgs.get(i).full != null) { viewerImg = imgMsgs.get(i).full; return; }
    }
    for (int i = 0; i < hitRects.size(); i++) {
      if (hitRects.get(i).hit(mouseX, mouseY)) {
        ChatMessage m = hitMsgs.get(i);
        chat.toggleReaction(m);
        popAt.put(m.id, millis());
        return;
      }
    }
  }

  boolean overDown() { return rDown.w > 0 && dist(mouseX, mouseY, rDown.x + rDown.w / 2, rDown.y + rDown.h / 2) < rDown.w / 2; }

  // 入力欄の文字を送る（空なら何もしない）
  void sendInput() {
    if (input.trim().length() == 0 || chat.sending) return;
    chat.send(input);
    input = "";
  }

  // 入力ウィンドウで文字を入力する。OK を押しても送らず、入力欄に入れるだけ（送信は紙飛行機で）
  void editWithDialog() {
    if (dialogOpen) return;
    dialogOpen = true;
    new Thread(new Runnable() { public void run() {
      try {
        String t = memoAskMultiline("メッセージを入力", input);   // キャンセルなら null、空にしたら ""
        if (t != null) input = t;
      } finally {
        dialogOpen = false;
      }
    }}).start();
  }

  // 【Android】指でドラッグしてスクロール（ホイールの代わり。拡大表示中・メニューを開いている間は動かさない）
  void mouseDragged() {
    if (!touchMoved || viewerImg != null || menuOpen) return;
    scroll -= dragDY;
    autoScroll = false;
  }

  // 【Android】スマホの「戻る」：拡大表示・メニュー・検索を閉じる。それ以外はハブへ
  void onBack() {
    if (viewerImg != null) { viewerImg = null; return; }
    if (menuOpen) { menuOpen = false; return; }
    if (search.active()) { search.clear(); return; }
    go(hubScreen);
  }
}
