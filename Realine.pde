/**
 * ============================================================
 *   「Real!ne」― 骨組み 【Android モード版】
 *   Processing 4.3.4 + Android Mode / 外部ライブラリ不要
 * ============================================================
 *  PC（Java モード）版から、Android で動くように書き換えたものです。
 *  主な違い:
 *    ・通信は java.net.http（Android に無い）ではなく HttpURLConnection
 *    ・入力ウィンドウ（Swing）の代わりに Android のダイアログ（AlertDialog）
 *    ・マウスカーソル・ホイール・キーボード操作は無し → タップとドラッグで操作
 *    ・スマホの「戻る」で 1 つ前の画面へ（ログイン画面・ハブ画面ではアプリを閉じる）
 *    ・ログイン情報・メモ・AI の APIキーは、アプリ専用の保存場所（getFilesDir）に保存
 *    ・画面は全画面（fullScreen）。縦長のスマホでも、下の部品は画面の下端に合わせる
 *
 *  ★ 必ずやること:
 *    メニュー「Android」→「Sketch Permissions」で INTERNET にチェック
 *    （チェックしないと、ログインもチャットも通信できません）
 *
 *  準備:
 *    下の SUPABASE_URL / SUPABASE_KEY を index.html と同じ値に、
 *    WEB_URL を Netlify のなかまSNS の URL に書き換えて実行。
 *
 *  ログイン画面の操作:
 *    入力欄をタップすると入力ウィンドウが開きます（日本語・貼り付けもOK）
 * ============================================================
 */

// ===================== ★ 設定 =====================
final String APP_NAME     = "Real!ne";   // ← 決まったらここを変える
final String SUPABASE_URL = "https://vgmdqikboftwnhomtbci.supabase.co";
final String SUPABASE_KEY = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InZnbWRxaWtib2Z0d25ob210YmNpIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY0NTIzMjYsImV4cCI6MjExMjAyODMyNn0.K8Cer4JUs7qDNsk3aYEJN6eQFOa7W0vf0o-M1qMYmmU";
final String WEB_URL      = "https://teal-pegasus-f8356d.netlify.app";  // 新規登録はWeb版で
final boolean AUTO_LOGIN  = false;   // false にすると毎回ログイン画面から（チームでテストするときに便利）
// ===================================================

// 色
final color INK = #111111, PAPER = #FFFFFF, GRAY = #8A8A8A, LIGHT = #E6E6E6, GREEN = #4BAF7D;

// ===================== ★ グリッド（画面を 横9 × 縦16 の正方形のマスに分けた目盛り） =====================
//  座標や大きさはすべてこの目盛りで指定しています。
//    g(n) … 1 = 1マスの大きさ。位置・幅・高さ・文字・線の太さ、すべてこれ1つ
//  【Android】スマホは 9:16 より縦長のことが多いので、マスは「横幅 ÷ 9」に合わせ、
//            画面の下にある部品（入力欄・＋ボタンなど）は height から逆算して下端にそろえています
final int GRID_COLS = 9, GRID_ROWS = 16;
float G;   // 1マスの大きさ（px）

void updateGrid() {
  G = min(width / (float) GRID_COLS, height / (float) GRID_ROWS);
}
float g(float n) { return n * G; }

PFont fTitle, fBold, fText, fSmall;
final Object authLock = new Object();
volatile String accessToken = null, refreshToken = null, myId = null;
volatile long tokenExpiresAt = 0;
volatile String myName = "";
String lastEmail = "";

Screen screen;
LoginScreen loginScreen;
HubScreen hubScreen;
ChatScreen chatScreen;
MemoScreen memoScreen;
AIScreen aiScreen;
SettingsScreen settingsScreen;

// ----画像----
PImage teamLogoImg, // チームロゴ
       chatImg,     // チャットアイコン
       memoImg,     // メモアイコン
       AIImg,       // AIアイコン
       sendImg;     // チャットの送信（紙飛行機）アイコン


// ============================================================
//  セットアップ / メインループ
// ============================================================
void settings() {
  fullScreen();     // 【Android】スマホの画面いっぱいに表示
  smooth(4);
}

void setup() {
  orientation(PORTRAIT);   // 【Android】縦画面で固定
  updateGrid();     // 目盛りを決める（フォントや画面を作る前に）
  frameRate(60);
  String base = pickFont();
  fTitle = createFont(base, g(0.5), true);      // 0.5マス
  fBold  = createFont(base, g(0.2), true);      // 0.2マス
  fText  = createFont(base, g(0.2), true);      // 0.2マス
  fSmall = createFont(base, g(0.1625), true);   // 約0.16マス

  loginScreen = new LoginScreen();
  hubScreen = new HubScreen();
  chatScreen = new ChatScreen();
  memoScreen = new MemoScreen();
  aiScreen = new AIScreen();
  settingsScreen = new SettingsScreen();
  loadImg();
  screen = loginScreen;
  if (configured()) {
    new Thread(new Runnable() { public void run() { autoLogin(); } }).start();
  }
}

void draw() {
  background(PAPER);
  if (backRequested) { backRequested = false; screen.onBack(); }
  screen.draw();
}

// 【Android】マウスカーソルは無いので、何もしない（PC版と同じ書き方のまま使えるように残してある）
final int ARROW = 0, TEXT = 2, HAND = 12;
void setCursor(int c) {}

// ============================================================
//  【Android】タッチ操作
//   ・指を離したときに「ほとんど動いていなければ」タップとして screen.mousePressed() を呼ぶ
//   ・指を動かしたら touchMoved = true になり、dragDY（前回からの縦の移動量）でスクロールできる
// ============================================================
float touchX, touchY, lastTouchY, dragDY = 0;
boolean touchMoved = false;
volatile boolean backRequested = false;

void mousePressed() {
  touchX = mouseX;
  touchY = mouseY;
  lastTouchY = mouseY;
  dragDY = 0;
  touchMoved = false;
  screen.touchStart();
}

void mouseDragged() {
  dragDY = mouseY - lastTouchY;
  lastTouchY = mouseY;
  if (!touchMoved && dist(mouseX, mouseY, touchX, touchY) > g(0.2)) touchMoved = true;
  screen.mouseDragged();
}

void mouseReleased() {
  if (!touchMoved) screen.mousePressed();   // タップ
  screen.mouseReleased();
  // 指を離したあと、最後に触った場所が「マウスが乗っている」扱いのままにならないように
  mouseX = -10000;
  mouseY = -10000;
}

// スマホの「戻る」ボタン（UI スレッドから呼ばれるので、合図だけ出して draw() で処理する）
public void onBackPressed() {
  backRequested = true;
}

void go(Screen s) {
  if (screen != null && screen != s) screen.leave();
  screen = s;
  s.enter();
}

// アプリを閉じる
void closeApp() {
  final android.app.Activity act = getActivity();
  if (act == null) return;
  act.runOnUiThread(new Runnable() { public void run() { act.finish(); } });
}

// ブラウザで URL を開く
void openUrl(final String url) {
  final android.app.Activity act = getActivity();
  if (act == null) return;
  act.runOnUiThread(new Runnable() { public void run() {
    try {
      act.startActivity(new android.content.Intent(android.content.Intent.ACTION_VIEW, android.net.Uri.parse(url)));
    } catch (Exception e) {}
  }});
}

// ============================================================
//  画面の基本形（機能を足すときはこれを継承する）
// ============================================================
abstract class Screen {
  void enter() {}
  void leave() {}   // ほかの画面に移るときに呼ばれる
  void draw() {}
  void touchStart() {}     // 【Android】指が触れた瞬間
  void mousePressed() {}   // 【Android】タップ（指を離したときに呼ばれる）
  void mouseDragged() {}
  void mouseReleased() {}
  void onBack() { closeApp(); }   // 【Android】スマホの「戻る」。何もしなければアプリを閉じる
}

// ============================================================
//  ログイン画面
// ============================================================
class LoginScreen extends Screen {
  TextField email = new TextField("メールアドレス", false);
  TextField pass  = new TextField("パスワード", true);
  Rect rLogin = new Rect(), rSignup = new Rect(), rShow = new Rect();
  volatile boolean busy = false;
  volatile boolean asking = false;   // 入力ウィンドウを出しているとき
  volatile String error = "";
  float appear = 0;

  LoginScreen() { email.focused = true; }

  void enter() {
    appear = 0;
    pass.value = "";
    error = "";
    email.value = lastEmail;
    email.focused = lastEmail.length() == 0;
    pass.focused = !email.focused;
  }

  void draw() {
    appear = min(1, appear + 0.04);
    float e = 1 - pow(1 - appear, 3);
    float cx = g(4.5);                              // 画面の横の中央
    float top = g(3.111) + (1 - e) * g(0.25);      // 上から約3.1マス目

    // チームのロゴ（data/logo.png があれば、タイトルの上に表示）
    if (teamLogoImg != null) {
      float maxW = g(3), maxH = g(2.5);                            // ロゴを表示する最大の大きさ（3×2.5マス）
      float sc = min(1, min(maxW / teamLogoImg.width, maxH / teamLogoImg.height));
      float lw = teamLogoImg.width * sc, lh = teamLogoImg.height * sc;
      float ly = g(1.630) + (1 - e) * g(0.25);                    // 上から約1.6マス目
      tint(255, 255 * e);
      image(teamLogoImg, cx - lw / 2, ly, lw, lh);
      noTint();
      top = ly + lh + g(1.125);                                    // タイトルをロゴの下にずらす
    }

    // アプリ名と下線
    textFont(fTitle);
    textAlign(CENTER, BASELINE);
    fill(INK, 255 * e);
    text(APP_NAME, cx, top);
    float tw = max(textWidth(APP_NAME) + g(0.5), g(2.5));
    stroke(INK, 255 * e);
    strokeWeight(g(0.025));
    float lineW = tw * e;
    line(cx - lineW / 2, top + g(0.275), cx + lineW / 2, top + g(0.275));
    noStroke();

    if (!configured()) {
      textFont(fSmall);
      fill(GRAY);
      textAlign(CENTER, TOP);
      text("スケッチ上部の SUPABASE_URL と SUPABASE_KEY を\n書き換えてください", cx, top + g(0.875));
      return;
    }

    // 入力欄（左右に 0.6マスずつ余白）
    float fx = g(0.6), fw = g(7.8), fy = top + g(1.15);
    email.layout(fx, fy, fw);
    pass.layout(fx, fy + g(1.15), fw);
    email.draw();
    pass.draw();

    // パスワード表示切り替え
    rShow.set(fx + fw - g(0.55), pass.y, g(0.55), pass.h);
    textFont(fSmall);
    textAlign(RIGHT, CENTER);
    fill(rShow.hit(mouseX, mouseY) ? INK : GRAY);
    text(pass.reveal ? "隠す" : "表示", fx + fw - g(0.15), pass.y + pass.h / 2 - g(0.0125));

    // エラー
    float by = pass.y + pass.h + g(0.55);
    if (error.length() > 0) {
      textFont(fSmall);
      textAlign(CENTER, CENTER);
      fill(INK);
      text("！ " + error, cx, pass.y + pass.h + g(0.275));
    }

    // ログインボタン（黒）
    rLogin.set(fx, by, fw, g(0.65));
    boolean hl = rLogin.hit(mouseX, mouseY) && !busy;
    noStroke();
    fill(busy ? GRAY : INK);
    rect(rLogin.x, rLogin.y + (hl ? g(0.0125) : 0), rLogin.w, rLogin.h, g(0.05));
    fill(PAPER);
    textFont(fBold);
    textAlign(CENTER, CENTER);
    text(busy ? "ログイン中" + dots() : "ログイン", cx, rLogin.y + rLogin.h / 2 - g(0.0125) + (hl ? g(0.0125) : 0));

    // 新規登録ボタン（白・枠線）
    rSignup.set(fx, by + g(0.85), fw, g(0.65));
    boolean hs = rSignup.hit(mouseX, mouseY);
    fill(hs ? #F4F4F4 : PAPER);
    stroke(INK);
    strokeWeight(g(0.01875));
    rect(rSignup.x, rSignup.y, rSignup.w, rSignup.h, g(0.05));
    noStroke();
    fill(INK);
    text("新規登録", cx, rSignup.y + rSignup.h / 2 - g(0.0125));

    textFont(fSmall);
    fill(GRAY);
    text("新規登録には招待コードが必要です", cx, rSignup.y + rSignup.h + g(0.275));
  }

  void mousePressed() {
    if (!configured() || busy || asking) return;
    if (rShow.hit(mouseX, mouseY)) { pass.reveal = !pass.reveal; return; }
    if (email.hit(mouseX, mouseY)) { focus(email); edit(email); return; }
    if (pass.hit(mouseX, mouseY))  { focus(pass); edit(pass); return; }
    if (rLogin.hit(mouseX, mouseY)) { submit(); return; }
    if (rSignup.hit(mouseX, mouseY)) { openUrl(WEB_URL); return; }
  }

  void focus(TextField f) {
    email.focused = (f == email);
    pass.focused = (f == pass);
  }

  // 【Android】入力欄をタップしたら入力ウィンドウを出す（日本語入力・貼り付けもできる）
  void edit(final TextField f) {
    asking = true;
    new Thread(new Runnable() { public void run() {
      try {
        String v = askInput(f.label, "", f.value, f.password ? ASK_PASSWORD : ASK_EMAIL);
        if (v != null) {
          v = v.replace("\n", "").replace("\r", "");
          f.value = f.password ? v : v.trim();
          error = "";
        }
      } finally {
        asking = false;
      }
    }}).start();
  }

  void submit() {
    if (email.value.trim().length() == 0) { error = "メールアドレスを入力してください"; focus(email); return; }
    if (pass.value.length() == 0) { error = "パスワードを入力してください"; focus(pass); return; }
    error = "";
    busy = true;
    new Thread(new Runnable() { public void run() { loginWorker(); } }).start();
  }
}

public void loginWorker() {
  LoginScreen ls = loginScreen;
  lastEmail = ls.email.value.trim();
  String err = signIn(lastEmail, ls.pass.value);
  if (err == null) err = checkMember();
  if (err != null) {
    ls.error = err;
    ls.busy = false;
    return;
  }
  ls.busy = false;
  chat.start();
  go(hubScreen);
}

public void autoLogin() {
  if (!AUTO_LOGIN) return;
  java.io.File f = sessionFile();
  if (!f.exists()) return;
  String txt = readTextFile(f);
  if (txt == null) return;
  String[] s = txt.split("\n");
  if (s.length == 0 || s[0].trim().length() == 0) return;
  refreshToken = s[0].trim();
  if (s.length > 1) { lastEmail = s[1].trim(); loginScreen.email.value = lastEmail; }
  loginScreen.busy = true;
  if (refreshSession() && checkMember() == null) {
    loginScreen.busy = false;
    chat.start();
    go(hubScreen);
  } else {
    clearSession(false);
    loginScreen.busy = false;
    loginScreen.enter();
  }
}

String dots() {
  int n = (frameCount / 20) % 4;
  String s = "";
  for (int i = 0; i < n; i++) s += ".";
  return s;
}

// ============================================================
//  ハブ画面（ログイン後）― チャット / メモ / AI を選ぶ
// ============================================================
class HubScreen extends Screen {
  Screen[] targets;
  Rect[] rows = new Rect[3];
  Rect rGear = new Rect();
  float gearSpin = 0;
  float appear = 0;

  HubScreen() { for (int i = 0; i < rows.length; i++) rows[i] = new Rect(); }

  void enter() { appear = 0; }

  void draw() {
    if (targets == null) targets = new Screen[]{ chatScreen, memoScreen, aiScreen };
    appear = min(1, appear + 0.05);

    // ---- 背景 ----
    fill(PAPER);
    rect(0,0,width, height);
    fill(GREEN, 25);
    rect(0,0,width, height);

    // ---- 上のバー：「！」・設定の歯車 ----
    fill(GREEN);
    rect(0,0,width, g(1));
    textFont(fTitle);
    textAlign(LEFT, CENTER);
    fill(PAPER);
    text("！", g(0.225), g(0.5));

    // 設定（歯車）
    rGear.set(g(8.175), g(0.25), g(0.55), g(0.55));
    boolean hg = rGear.hit(mouseX, mouseY);
    gearSpin += hg ? (PI-gearSpin)*0.2 : (0-gearSpin)*0.2;
    drawGear(rGear.x + g(0.275), rGear.y + g(0.275), g(0.25), gearSpin, hg);
    // ---- 3 つの機能ボタン（すべて Processing の図形で描く） ----
    float bw = g(7.5);       // ボタンの横幅（左右に 0.75マスずつ余白）
    float bh = g(2.5);       // ボタンの高さ
    float gap = g(1);      // ボタンどうしの間隔
    float total = bh * 3 + gap * 2;
    float areaTop = g(5), areaBottom = height - g(1);   // ボタンを置ける範囲（【Android】下は画面の下端から）
    float y = max(areaTop + g(0.25), (areaTop + areaBottom) / 2 - total / 2);   // 縦方向の中央にそろえる

    for (int i = 0; i < 3; i++) {
      float d = constrain(appear * 1.7 - i * 0.18, 0, 1);
      float ease = 1 - pow(1 - d, 3);
      Rect r = rows[i].set((width - bw) / 2, y + (1 - ease) * g(0.225), bw, bh);
      boolean h = r.hit(mouseX, mouseY);

      if (i == 0) drawChatButton(r, h, ease);
      else if (i == 1) drawMemoButton(r, h, ease);
      else drawAIButton(r, h, ease);

      // チャットの未読数（右上の角）
      int unread = (i == 0) ? chat.totalUnread() : 0;
      if (unread > 0) drawBadge(r.x + r.w - g(0.025), r.y + g(0.025), unread, ease);

      y += bh + gap;
    }
  }

  // ============================================================
  //  ★ 3 つのボタンの見た目
  //  それぞれ担当の人が自由に描き替えてください。
  //    r      … ボタンの位置と大きさ（r.x, r.y, r.w, r.h）
  //    h      … 指が触れていれば true（【Android】スマホでは押している間だけ）
  //    ease   … 画面を開いたときの出てくる動き（0 → 1）。透明度などに使う
  //    push   … 押したときの沈み込み（p.x / p.y に足すと押した感じが出る）
  // ============================================================

  // ---- チャット：吹き出しのアイコン ----
  void drawChatButton(Rect r, boolean h, float ease) {
    float push = buttonFrame(r, h, ease);
    float ix = r.x + g(0.775) + push, iy = r.y + r.h / 2 + push;   // アイコンの中心
    float bounce = h ? sin(frameCount * 0.15) * g(0.035) : 0;   // 乗せると弾む

    // 画像（data/icon_chat.png）があれば画像を表示。無ければ下の図形で描く
    if (drawIcon(chatImg, ix, iy + bounce, 0, 1, ease)) {
      buttonText(r, "チャット", "みんなと話す", push, ease);
      buttonArrow(r, h, push, ease);
      return;
    }

    stroke(INK, 255 * ease);
    strokeWeight(g(0.0375));
    fill(PAPER);
    rect(ix - g(0.375), iy - g(0.3), g(0.75), g(0.5), g(0.125));   // 吹き出し
    noStroke();
    fill(INK, 255 * ease);
    triangle(ix - g(0.175), iy + g(0.175), ix - g(0.025), iy + g(0.175), ix - g(0.225), iy + g(0.35));   // しっぽ
    fill(PAPER);
    triangle(ix - g(0.15), iy + g(0.15), ix - g(0.05), iy + g(0.15), ix - g(0.175), iy + g(0.275));
    fill(INK, 255 * ease);
    for (int k = -1; k <= 1; k++) ellipse(ix + k * g(0.1625), iy - g(0.05) + (k == 0 ? bounce : -bounce), g(0.0875), g(0.0875));
    buttonText(r, "チャット", "みんなと話す", push, ease);
    buttonArrow(r, h, push, ease);
  }

  // ---- メモ：「！」が書かれた紙のアイコン ----
  void drawMemoButton(Rect r, boolean h, float ease) {
    float push = buttonFrame(r, h, ease);
    float ix = r.x + g(0.775) + push, iy = r.y + r.h / 2 + push;
    float tilt = h ? sin(frameCount * 0.15) * 0.06 : 0;      // 乗せると紙が揺れる

    // 画像（data/icon_memo.png）があれば画像を表示。無ければ下の図形で描く
    if (drawIcon(memoImg, ix, iy, tilt, 1, ease)) {
      buttonText(r, "メモ", "驚きを書きとめる", push, ease);
      buttonArrow(r, h, push, ease);
      return;
    }

    pushMatrix();
    translate(ix, iy);
    rotate(tilt);
    stroke(INK, 255 * ease);
    strokeWeight(g(0.0375));
    fill(PAPER);
    beginShape();                                            // 右上が折れた紙
    vertex(-g(0.275), -g(0.375)); vertex(g(0.15), -g(0.375)); vertex(g(0.3), -g(0.225));
    vertex(g(0.3), g(0.375)); vertex(-g(0.275), g(0.375));
    endShape(CLOSE);
    line(g(0.15), -g(0.375), g(0.15), -g(0.225));
    line(g(0.15), -g(0.225), g(0.3), -g(0.225));
    strokeWeight(g(0.025));
    line(-g(0.15), -g(0.05), g(0.175), -g(0.05));
    line(-g(0.15), g(0.1), g(0.175), g(0.1));
    line(-g(0.15), g(0.25), g(0.05), g(0.25));
    noStroke();
    fill(INK, 255 * ease);
    rect(-g(0.175), -g(0.3), g(0.0625), g(0.15), g(0.025));   // 左上の「！」
    ellipse(-g(0.14375), -g(0.0875), g(0.0625), g(0.0625));
    popMatrix();
    buttonText(r, "メモ", "驚きを書きとめる", push, ease);
    buttonArrow(r, h, push, ease);
  }

  // ---- AI：きらめき（星）のアイコン ----
  void drawAIButton(Rect r, boolean h, float ease) {
    float push = buttonFrame(r, h, ease);
    float ix = r.x + g(0.775) + push, iy = r.y + r.h / 2 + push;
    float pulse = h ? 1 + sin(frameCount * 0.15) * 0.12 : 1;  // 乗せると脈打つ

    // 画像（data/icon_AI.png）があれば画像を表示。無ければ下の図形で描く
    // 画像は大きくなりすぎないよう、脈打つ幅を半分にしている
    if (drawIcon(AIImg, ix, iy, 0, 1 + (pulse - 1) * 0.5, ease)) {
      buttonText(r, "AI", "AIアシスタント（準備中）", push, ease);
      buttonArrow(r, h, push, ease);
      return;
    }

    noStroke();
    fill(INK, 255 * ease);
    sparkle(ix - g(0.05), iy + g(0.05), g(0.325) * pulse);
    sparkle(ix + g(0.25), iy - g(0.225), g(0.1375) / pulse);
    buttonText(r, "AI", "AIアシスタント（準備中）", push, ease);
    buttonArrow(r, h, push, ease);
  }

  // ---- ボタン共通の部品 ----
  // 影つきの緑色ボタンを描いて、押し込み量を返す
  float buttonFrame(Rect r, boolean h, float ease) {
    float push = h ? (mousePressed ? g(0.075) : g(0.0375)) : 0;
    noStroke();
    fill(INK, 255 * ease);
    rect(r.x + g(0.075), r.y + g(0.075), r.w, r.h, g(0.2));   // 影
    fill(GREEN);
    rect(r.x + push, r.y + push, r.w, r.h, g(0.2));             // 本体
    return push;
  }

  void buttonText(Rect r, String label, String sub, float push, float ease) {
    float tx = r.x + g(1.5) + push, ty = r.y + r.h / 2 + push;
    fill(PAPER, 255 * ease);
    textFont(fTitle);
    textSize(g(0.375));
    textAlign(LEFT, CENTER);
    text(label, tx, ty - g(0.15));
    textFont(fSmall);
    text(sub, tx + g(0.025), ty + g(0.275));
  }

  void buttonArrow(Rect r, boolean h, float push, float ease) {
    stroke(PAPER, 255 * ease);
    strokeWeight(g(0.03125));
    float ax = r.x + r.w - g(0.425) + push + (h ? g(0.05) : 0), ay = r.y + r.h / 2 + push;
    line(ax - g(0.2), ay, ax, ay);
    line(ax - g(0.0875), ay - g(0.1), ax, ay);
    line(ax - g(0.0875), ay + g(0.1), ax, ay);
    noStroke();
  }

  // アイコン画像を (cx, cy) を中心に、1マス四方の枠に収めて描く
  //   angle … 回転（ラジアン）  s … 大きさの倍率（1 = 1マス）  ease … 出てくる動き（透明度）
  //   画像が無い（null）ときは何も描かずに false を返す
  boolean drawIcon(PImage img, float cx, float cy, float angle, float s, float ease) {
    if (img == null) return false;
    float sc = min(g(1) / img.width, g(1) / img.height) * s;
    pushMatrix();
    translate(cx, cy);
    rotate(angle);
    imageMode(CENTER);
    tint(255, 255 * ease);
    image(img, 0, 0, img.width * sc, img.height * sc);
    noTint();
    imageMode(CORNER);
    popMatrix();
    return true;
  }

  // 4 つの角があるきらめき
  void sparkle(float cx, float cy, float r) {
    beginShape();
    for (int k = 0; k < 8; k++) {
      float a = -HALF_PI + k * QUARTER_PI;
      float rr = (k % 2 == 0) ? r : r * 0.28;
      vertex(cx + cos(a) * rr, cy + sin(a) * rr);
    }
    endShape(CLOSE);
  }

  // 黒い丸に白い数字
  void drawBadge(float cx, float cy, int n, float ease) {
    String t = n > 99 ? "99+" : str(n);
    textFont(fBold);
    float d = max(g(0.375), textWidth(t) + g(0.2));
    noStroke();
    fill(INK, 255 * ease);
    ellipse(cx, cy, d, g(0.375));
    fill(PAPER, 255 * ease);
    textAlign(CENTER, CENTER);
    text(t, cx, cy - g(0.0125));
  }

  void mousePressed() {
    if (rGear.hit(mouseX, mouseY)) { go(settingsScreen); return; }
    for (int i = 0; i < rows.length; i++) {
      if (rows[i].hit(mouseX, mouseY)) { go(targets[i]); return; }
    }
  }
}

// 画像を読み込んで表示サイズに縮める
void scaleImg(PImage Img, float scw, float sch) {
  if (Img != null) {
    float sc = min(1, min(scw / Img.width, sch / Img.height));   // 画像の比率を変える
    if (sc < 1) Img.resize(max(1, round(Img.width * sc)), max(1, round(Img.height * sc)));  // 倍率が1未満なら、画像そのものを縮める
  }
}

void loadImg() {
  teamLogoImg = loadIfExists("logo");
  scaleImg(teamLogoImg, g(3), g(2.5));
  chatImg = loadIfExists("icon_chat");
  scaleImg(chatImg, g(1), g(1));
  memoImg = loadIfExists("icon_memo");
  scaleImg(memoImg, g(1), g(1));
  AIImg = loadIfExists("icon_AI");
  scaleImg(AIImg, g(1), g(1));
  sendImg = loadIfExists("icon_send");
  scaleImg(sendImg, g(0.9), g(0.9));
}

// 【Android】data フォルダの中身はアプリの中（assets）に入るので、そこにあるか確かめてから読み込む
String[] assetList = null;
PImage loadIfExists(String base) {
  try {
    if (assetList == null) assetList = getActivity().getAssets().list("");
  } catch (Exception e) {
    assetList = new String[0];
  }
  String[] exts = {".png", ".jpg", ".jpeg"};
  for (String e : exts) {
    for (String a : assetList) {
      if (a.equals(base + e)) {
        try {
          PImage im = loadImage(base + e);
          if (im != null && im.width > 0) return im;
        } catch (Exception ex) {}
      }
    }
  }
  return null;
}

// 歯車のアイコン（Processing の図形だけで描く）
void drawGear(float cx, float cy, float r, float rot, boolean filled) {
  pushMatrix();
  translate(cx, cy);
  rotate(rot);
  noStroke();
  fill(PAPER);
  int teeth = 8;
  for (int i = 0; i < teeth; i++) {
    pushMatrix();
    rotate(TWO_PI * i / teeth);
    rect(-r * 0.2, -r, r * 0.4, r * 0.5, g(0.025));
    popMatrix();
  }
  ellipse(0, 0, r * 1.5, r * 1.5);
  ellipse(0, 0, r * 1.5 - g(0.075), r * 1.5 - g(0.075));
  fill(GREEN);
  ellipse(0, 0, r * 0.55, r * 0.55);
  if (filled) { fill(INK, 50); ellipse(0, 0, r * 0.55 - g(1), r * 0.55 - g(1)); }
  popMatrix();
}

// ============================================================
//  各機能の画面（いまは仮。ここを本物に作り替えていく）
// ============================================================
class FeatureScreen extends Screen {
  String title, note;
  Rect rBack = new Rect();
  FeatureScreen(String title, String note) { this.title = title; this.note = note; }

  void draw() {
    drawHeader();
    drawBody();
  }

  // 上のバー（← 戻る ／ 画面名）
  void drawHeader() {
    rBack.set(0, 0, g(1.2), g(1.274));   // 【Android】指で押しやすいよう、判定を少し広めに
    boolean hb = rBack.hit(mouseX, mouseY);
    stroke(INK);
    strokeWeight(g(0.03125));
    float bx = g(0.375) - (hb ? g(0.0375) : 0), by = g(0.681);
    line(bx, by, bx + g(0.225), by);
    line(bx, by, bx + g(0.1), by - g(0.1));
    line(bx, by, bx + g(0.1), by + g(0.1));
    noStroke();
    fill(INK);
    textFont(fBold);
    textAlign(CENTER, CENTER);
    text(title, g(4.5), g(0.667));
    stroke(INK);
    strokeWeight(g(0.0125));
    line(0, g(1.274), width, g(1.274));   // 上のバーの下線（約1.3マス目）
    noStroke();
  }

  void drawBody() {
    fill(GRAY);
    textFont(fText);
    textAlign(CENTER, CENTER);
    text(note, g(4.5), height / 2);
  }

  void mousePressed() {
    if (rBack.hit(mouseX, mouseY)) go(hubScreen);
  }

  void onBack() { go(hubScreen); }   // 【Android】「戻る」でハブへ
}

// ------------------------------------------------------------
//  チャット画面（メンバー全員で 1 つの部屋）
//  ・相手のメッセージをタップすると「！」のリアクション（もう一度タップで取り消し）
//  ・下の入力欄をタップすると入力ウィンドウ。入力した文字は入力欄に入るだけで、
//    紙飛行機（data/icon_send.png）を押したときに送信される
//  【Android】一覧は指でドラッグしてスクロール。入力欄・一覧の下端は画面の下端に合わせる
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
  PFont fMsg, fName, fInfo;
  color bgColor, mineColor;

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
  }

  void leave() {
    chat.leaveRoom();      // 部屋から出る
  }

  void draw() {
    background(bgColor);
    drawBody();
    drawHeader();          // メッセージが上に流れても隠れるよう、バーは最後に描く
  }

  // 上の緑のバー（＜ で戻る）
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
    fill(PAPER);
    textFont(fName);
    textAlign(CENTER, CENTER);
    text("チャット（" + chat.memberCount() + "人）", g(4.5), g(0.48));
  }

  void drawBody() {
    ArrayList<ChatMessage> msgs = chat.getMessages();
    float top = g(1), bottom = height - g(1.7);   // メッセージを並べる範囲（【Android】下は画面の下端から）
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
    float total = g(0.4);
    for (int i = 0; i < msgs.size(); i++) {
      ChatMessage m = msgs.get(i);
      ArrayList<String> ls = wrapLines(m.body, maxW - padX * 2);
      wrapped.add(ls);
      blockH[i] = (m.mine ? 0 : headH) + ls.size() * lineH + padV * 2 + (chat.reactionCount(m) > 0 ? reactH : 0) + gap;
      total += blockH[i];
    }
    float maxScroll = max(0, total - (bottom - top));
    if (chat.version != seenVersion) { scroll = maxScroll; seenVersion = chat.version; }   // 新着で一番下へ
    scroll = constrain(scroll, 0, maxScroll);

    // 2) 描く
    hitRects.clear();
    hitMsgs.clear();
    boolean mouseIn = mouseY > top && mouseY < bottom;
    // 【Android】clip() は使わない（上はあとで描くバー、下は背景の色で隠す）
    float y = top + g(0.4) - scroll;
    for (int i = 0; i < msgs.size(); i++) {
      ChatMessage m = msgs.get(i);
      if (y > bottom || y + blockH[i] < top) { y += blockH[i]; continue; }   // 画面の外は描かない
      ArrayList<String> ls = wrapped.get(i);
      textFont(fMsg);
      float tw = 0;
      for (String l : ls) tw = max(tw, textWidth(l));
      float bw = tw + padX * 2, bh = ls.size() * lineH + padV * 2;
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

      boolean hover = !m.mine && mouseIn && mouseX >= bx && mouseX <= bx + bw && mouseY >= by && mouseY <= by + bh;
      if (hover) setCursor(HAND);
      drawBubble(bx, by, bw, bh, m.mine, m.mine ? mineColor : (hover ? lerpColor(PAPER, GREEN, 0.12) : PAPER));
      fill(INK); textFont(fMsg); textAlign(LEFT, TOP);
      for (int j = 0; j < ls.size(); j++) text(ls.get(j), bx + padX, by + padV + j * lineH + g(0.04));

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
          if (mouseIn && pill.hit(mouseX, mouseY)) setCursor(HAND);
        }
      }
      y += blockH[i];
    }
    noStroke();
    fill(bgColor);
    rect(0, bottom, width, height - bottom);   // 一覧の下にはみ出した分を隠す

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
    if (rField.hit(mouseX, mouseY)) setCursor(HAND);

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
    textFont(fName);
    String label = "！" + n;
    float w = textWidth(label) + g(0.45), h = g(0.55);
    pushMatrix();
    translate(x + w / 2, y + h / 2);
    scale(sc);
    noStroke();
    fill(INK);
    rect(-w / 2 + g(0.04), -h / 2 + g(0.04), w, h, g(0.15));
    fill(byMe ? lerpColor(GREEN, PAPER, 0.55) : PAPER);
    rect(-w / 2, -h / 2, w, h, g(0.15));
    fill(INK);
    textAlign(CENTER, CENTER);
    text(label, 0, -g(0.02));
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

  // 【Android】指でドラッグしてスクロール
  void mouseDragged() {
    if (touchMoved) scroll -= dragDY;
  }

  // 【Android】タップ（指を離したときに呼ばれる）
  void mousePressed() {
    super.mousePressed();   // 左上の「＜」でハブへ
    if (screen != this) return;
    if (rSend.hit(mouseX, mouseY)) { sendInput(); return; }
    if (rField.hit(mouseX, mouseY)) { editWithDialog(); return; }
    for (int i = 0; i < hitRects.size(); i++) {
      if (hitRects.get(i).hit(mouseX, mouseY)) {
        ChatMessage m = hitMsgs.get(i);
        chat.toggleReaction(m);
        popAt.put(m.id, millis());
        return;
      }
    }
  }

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
        String t = memoAskMultiline("メッセージを入力", input);   // MemoScreen.pde の入力ウィンドウ（キャンセルなら null、空にしたら ""）
        if (t != null) input = t;
      } finally {
        dialogOpen = false;
      }
    }}).start();
  }
}

// 設定画面（名前・メールアドレス・ログアウト）
class SettingsScreen extends FeatureScreen {
  Rect rLogout = new Rect(), rLogoutAll = new Rect();
  SettingsScreen() { super("設定", ""); }

  void drawBody() {
    float x = g(0.4), w = g(8.2);   // 左右に 0.4マスずつ余白
    textAlign(LEFT, TOP);
    textFont(fSmall); fill(GRAY);
    text("表示名", x, g(1.748));
    textFont(fBold); fill(INK);
    text(myName, x, g(2.074));
    stroke(LIGHT); strokeWeight(g(0.0125));
    line(x, g(2.607), x + w, g(2.607));
    noStroke();
    textFont(fSmall); fill(GRAY);
    text("メールアドレス", x, g(2.904));
    textFont(fText); fill(INK);
    text(lastEmail.length() > 0 ? lastEmail : "―", x, g(3.230));
    stroke(LIGHT);
    line(x, g(3.763), x + w, g(3.763));
    noStroke();
    textFont(fSmall); fill(GRAY);
    text("表示名やアイコンの色は、Web版のプロフィールから変更できます", x, g(4));

    rLogout.set(x, height - g(1.778), w, g(0.65));   // 【Android】画面の下端から約1.8マスの位置
    boolean h = rLogout.hit(mouseX, mouseY);
    fill(INK);
    rect(rLogout.x + g(0.0625), rLogout.y + g(0.0625), rLogout.w, rLogout.h, g(0.025));
    fill(h ? #F2F2F2 : PAPER);
    stroke(INK); strokeWeight(g(0.03125));
    rect(rLogout.x, rLogout.y, rLogout.w, rLogout.h, g(0.025));
    noStroke();
    fill(INK);
    textFont(fBold);
    textAlign(CENTER, CENTER);
    text("ログアウト", rLogout.x + rLogout.w / 2, rLogout.y + rLogout.h / 2 - g(0.0125));

    // すべての端末からログアウト（ほかの端末に残ったログインも無効にする）
    rLogoutAll.set(x, height - g(2.7), w, g(0.6));
    boolean h2 = rLogoutAll.hit(mouseX, mouseY);
    textFont(fSmall);
    fill(h2 ? INK : GRAY);
    text("すべての端末からログアウト", rLogoutAll.x + rLogoutAll.w / 2, rLogoutAll.y + rLogoutAll.h / 2);
  }

  void mousePressed() {
    super.mousePressed();
    if (rLogout.hit(mouseX, mouseY)) { clearSession(false); go(loginScreen); return; }
    if (rLogoutAll.hit(mouseX, mouseY)) { clearSession(true); go(loginScreen); }
  }
}


String fitText(String s, float maxW) {
  if (textWidth(s) <= maxW) return s;
  String t = s;
  while (t.length() > 0 && textWidth(t + "…") > maxW) t = t.substring(0, t.length() - 1);
  return t + "…";
}

// ============================================================
//  入力欄（白地に黒い下線だけのシンプルな形）
//  【Android】文字の入力は、タップで開く入力ウィンドウで行う（LoginScreen.edit）
// ============================================================
class TextField {
  String label;
  volatile String value = "";
  boolean password, focused = false, reveal = false;
  float x, y, w, h;

  TextField(String label, boolean password) { this.label = label; this.password = password; }

  // 位置と幅を決める（高さは 0.6マスで固定）
  void layout(float x, float y, float w) { this.x = x; this.y = y; this.w = w; this.h = g(0.6); }

  boolean hit(float px, float py) { return px >= x && px <= x + w && py >= y - g(0.325) && py <= y + h; }

  void draw() {
    textFont(fSmall);
    textAlign(LEFT, BOTTOM);
    fill(focused ? INK : GRAY);
    text(label, x, y - g(0.075));

    noStroke();
    fill(focused ? #F7F7F7 : PAPER);
    rect(x, y, w, h);
    stroke(focused ? INK : LIGHT);
    strokeWeight(focused ? g(0.025) : g(0.01875));
    line(x, y + h, x + w, y + h);
    if (!focused) { stroke(LIGHT); strokeWeight(g(0.0125)); noFill(); rect(x, y, w, h); }
    noStroke();

    textFont(fText);
    textAlign(LEFT, CENTER);
    String v = value;
    String shown = (password && !reveal) ? mask(v.length()) : v;
    float maxW = w - (password ? g(0.875) : g(0.35));
    while (shown.length() > 0 && textWidth(shown) > maxW) shown = shown.substring(1);
    if (v.length() == 0) {
      fill(GRAY);
      text("タップして入力", x + g(0.175), y + h / 2 - g(0.0125));
    } else {
      fill(INK);
      text(shown, x + g(0.175), y + h / 2 - g(0.0125));
    }
  }

  String mask(int n) {
    StringBuilder sb = new StringBuilder();
    for (int i = 0; i < n; i++) sb.append('●');
    return sb.toString();
  }
}

class Rect {
  float x, y, w, h;
  Rect set(float x, float y, float w, float h) { this.x = x; this.y = y; this.w = w; this.h = h; return this; }
  boolean hit(float px, float py) { return px >= x && px <= x + w && py >= y && py <= y + h; }
}

// ============================================================
//  ログイン・通信（各機能から共通で使う）
// ============================================================
boolean configured() {
  return SUPABASE_URL.startsWith("https://") && !SUPABASE_URL.contains("xxxxxxxx") && SUPABASE_KEY.length() > 30;
}

// 成功なら null、失敗なら日本語のエラー文を返す
String signIn(String email, String pass) {
  JSONObject o = new JSONObject();
  o.setString("email", email);
  o.setString("password", pass);
  ApiResult r = requestOnce("POST", "/auth/v1/token?grant_type=password", o.toString(), null, false);
  if (r.status == -1) return "通信できませんでした（" + r.body + "）";   // （ ）の中に原因が出る。INTERNET の許可も確認
  if (!r.ok()) {
    String m = apiError(r);
    if (m.contains("Invalid login credentials")) return "メールアドレスかパスワードが違います";
    if (m.contains("Email not confirmed")) return "メールアドレスの確認が済んでいません";
    return m;
  }
  return applySession(r.body) ? null : "ログイン情報を読み取れませんでした";
}

String checkMember() {
  ApiResult r = request("GET", "/rest/v1/profiles?select=display_name,is_member&id=eq." + myId, null, null);
  if (!r.ok()) return "プロフィールを読み込めませんでした";
  JSONArray a = parseJSONArray(r.body);
  if (a == null || a.size() == 0) return "プロフィールが見つかりません";
  JSONObject me = a.getJSONObject(0);
  if (!me.getBoolean("is_member")) { clearSession(false); return "まだメンバーではありません（新規登録から招待コードを入力）"; }
  myName = me.getString("display_name");
  return null;
}

boolean applySession(String body) {
  try {
    JSONObject s = parseJSONObject(body);
    accessToken = s.getString("access_token");
    refreshToken = s.getString("refresh_token");
    tokenExpiresAt = System.currentTimeMillis() + s.getInt("expires_in", 3600) * 1000L;
    myId = s.getJSONObject("user").getString("id");
    if (AUTO_LOGIN) writeTextFile(sessionFile(), refreshToken + "\n" + lastEmail);
    return true;
  } catch (Exception e) {
    return false;
  }
}

boolean refreshSession() {
  synchronized (authLock) {
    if (refreshToken == null) return false;
    JSONObject o = new JSONObject();
    o.setString("refresh_token", refreshToken);
    ApiResult r = requestOnce("POST", "/auth/v1/token?grant_type=refresh_token", o.toString(), null, false);
    if (!r.ok()) return false;
    return applySession(r.body);
  }
}

void ensureToken() {
  synchronized (authLock) {
    if (accessToken != null && System.currentTimeMillis() > tokenExpiresAt - 60000) refreshSession();
  }
}

// 【Android】ログイン情報の保存場所：アプリ専用のフォルダ（ほかのアプリからは見えない）
java.io.File sessionFile() {
  return new java.io.File(getActivity().getFilesDir(), "session.txt");
}

// ログアウト。global = true なら、ほかの端末に残っているログインもすべて無効にする
void clearSession(boolean global) {
  final String token = accessToken;
  final String scope = global ? "global" : "local";
  if (token != null) {
    new Thread(new Runnable() { public void run() {
      java.net.HttpURLConnection c = null;
      try {
        c = (java.net.HttpURLConnection) new java.net.URL(SUPABASE_URL + "/auth/v1/logout?scope=" + scope).openConnection();
        c.setConnectTimeout(10000);
        c.setReadTimeout(10000);
        c.setRequestMethod("POST");
        c.setRequestProperty("apikey", SUPABASE_KEY);
        c.setRequestProperty("Authorization", "Bearer " + token);
        c.setDoOutput(true);
        c.setFixedLengthStreamingMode(0);
        c.getOutputStream().close();
        c.getResponseCode();
      } catch (Exception e) {
      } finally {
        if (c != null) c.disconnect();
      }
    }}).start();
  }
  chat.stop();
  memo.reset();
  accessToken = null;
  refreshToken = null;
  myId = null;
  myName = "";
  try {
    java.io.File f = sessionFile();
    if (f.exists()) f.delete();
  } catch (Exception e) {}
}

class ApiResult {
  int status;
  String body;
  ApiResult(int s, String b) { status = s; body = b == null ? "" : b; }
  boolean ok() { return status >= 200 && status < 300; }
}

// ログインが必要な通信（期限切れなら自動で更新して 1 回だけやり直す）
ApiResult request(String method, String path, String json, String prefer) {
  ensureToken();
  ApiResult r = requestOnce(method, path, json, prefer, true);
  if (r.status == 401 && refreshSession()) r = requestOnce(method, path, json, prefer, true);
  return r;
}

// 【Android】java.net.http は Android に無いので、HttpURLConnection で通信する
//  ※ 通信は必ず別スレッドから呼ぶ（draw() などから直接呼ぶと Android ではエラーになる）
ApiResult requestOnce(String method, String path, String json, String prefer, boolean auth) {
  java.net.HttpURLConnection c = null;
  try {
    c = (java.net.HttpURLConnection) new java.net.URL(SUPABASE_URL + path).openConnection();
    c.setConnectTimeout(10000);
    c.setReadTimeout(15000);
    c.setRequestMethod(method);
    c.setRequestProperty("apikey", SUPABASE_KEY);
    c.setRequestProperty("Content-Type", "application/json");
    if (auth && accessToken != null) c.setRequestProperty("Authorization", "Bearer " + accessToken);
    if (prefer != null) c.setRequestProperty("Prefer", prefer);
    if (json != null) {
      byte[] data = json.getBytes("UTF-8");
      c.setDoOutput(true);
      c.setFixedLengthStreamingMode(data.length);
      java.io.OutputStream os = c.getOutputStream();
      os.write(data);
      os.close();
    } else if (method.equals("POST")) {
      c.setDoOutput(true);
      c.setFixedLengthStreamingMode(0);
      c.getOutputStream().close();
    }
    int code = c.getResponseCode();
    java.io.InputStream in = code >= 400 ? c.getErrorStream() : c.getInputStream();
    return new ApiResult(code, readAll(in));
  } catch (Exception e) {
    return new ApiResult(-1, String.valueOf(e.getMessage()));
  } finally {
    if (c != null) c.disconnect();
  }
}

String apiError(ApiResult r) {
  try {
    JSONObject o = parseJSONObject(r.body);
    if (o != null) {
      if (o.hasKey("message")) return o.getString("message");
      if (o.hasKey("msg")) return o.getString("msg");
      if (o.hasKey("error_description")) return o.getString("error_description");
    }
  } catch (Exception e) {}
  return "エラー（" + r.status + "）";
}

// ============================================================
//  【Android】ファイルの読み書き・時刻（どのタブからでも使えます）
// ============================================================

// ストリームを最後まで読んで文字列にする（読み終わったら閉じる）
String readAll(java.io.InputStream in) {
  if (in == null) return "";
  try {
    java.io.ByteArrayOutputStream out = new java.io.ByteArrayOutputStream();
    byte[] buf = new byte[8192];
    int n;
    while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
    return new String(out.toByteArray(), "UTF-8");
  } catch (Exception e) {
    return "";
  } finally {
    try { in.close(); } catch (Exception e) {}
  }
}

String readTextFile(java.io.File f) {
  try {
    if (!f.exists()) return null;
    return readAll(new java.io.FileInputStream(f));
  } catch (Exception e) {
    return null;
  }
}

boolean writeTextFile(java.io.File f, String s) {
  java.io.FileOutputStream out = null;
  try {
    if (f.getParentFile() != null) f.getParentFile().mkdirs();
    out = new java.io.FileOutputStream(f);
    out.write(s.getBytes("UTF-8"));
    out.flush();
    return true;
  } catch (Exception e) {
    return false;
  } finally {
    try { if (out != null) out.close(); } catch (Exception e) {}
  }
}

// "2026-12-06T06:42:10.123456+00:00" のような時刻を、1970年からのミリ秒にする（読めなければ 0）
// （java.time は古い Android に無いので、自分で読み取る）
long isoToMillis(String s) {
  try {
    if (s == null || s.length() < 19) return 0;
    java.text.SimpleDateFormat f = new java.text.SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", java.util.Locale.US);
    f.setTimeZone(java.util.TimeZone.getTimeZone("UTC"));
    long t = f.parse(s.substring(0, 19).replace(' ', 'T')).getTime();
    String rest = s.substring(19);
    int i = 0;
    if (rest.startsWith(".")) {
      i = 1;
      String digits = "";
      while (i < rest.length() && Character.isDigit(rest.charAt(i))) { digits += rest.charAt(i); i++; }
      if (digits.length() > 0) t += Integer.parseInt((digits + "000").substring(0, 3));
    }
    String tz = rest.substring(i);
    if (tz.length() >= 3 && (tz.charAt(0) == '+' || tz.charAt(0) == '-')) {
      int sign = tz.charAt(0) == '+' ? 1 : -1;
      int hh = Integer.parseInt(tz.substring(1, 3));
      int mm = tz.length() >= 6 ? Integer.parseInt(tz.substring(4, 6)) : 0;
      t -= sign * (hh * 3600000L + mm * 60000L);
    }
    return t;   // 「Z」や何も付いていないときは UTC のまま
  } catch (Exception e) {
    return 0;
  }
}

// いまの時刻を "2026-12-10T08:15:30.123Z"（UTC）の形で
String isoNow() {
  java.text.SimpleDateFormat f = new java.text.SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", java.util.Locale.US);
  f.setTimeZone(java.util.TimeZone.getTimeZone("UTC"));
  return f.format(new java.util.Date());
}

// 今日の 0 時（スマホの時刻の設定で）
long startOfTodayMillis() {
  java.util.Calendar c = java.util.Calendar.getInstance();
  c.set(java.util.Calendar.HOUR_OF_DAY, 0);
  c.set(java.util.Calendar.MINUTE, 0);
  c.set(java.util.Calendar.SECOND, 0);
  c.set(java.util.Calendar.MILLISECOND, 0);
  return c.getTimeInMillis();
}

// ============================================================
//  【Android】入力ウィンドウ（Swing の JOptionPane の代わり）
//  ・どれも「入力が終わるまで待つ」ので、draw() やタップの処理から直接呼ばず、
//    必ず別スレッド（new Thread）から呼んでください
// ============================================================
final int ASK_LINE = 0, ASK_MULTI = 1, ASK_EMAIL = 2, ASK_PASSWORD = 3;

int dp(float v) { return round(v * getActivity().getResources().getDisplayMetrics().density); }

android.widget.LinearLayout dialogBox(android.content.Context ctx) {
  android.widget.LinearLayout box = new android.widget.LinearLayout(ctx);
  box.setOrientation(android.widget.LinearLayout.VERTICAL);
  box.setPadding(dp(20), dp(8), dp(20), dp(4));
  return box;
}

android.widget.TextView dialogLabel(android.content.Context ctx, String text) {
  android.widget.TextView tv = new android.widget.TextView(ctx);
  tv.setText(text);
  tv.setPadding(0, dp(10), 0, dp(2));
  return tv;
}

// 文字を入力してもらう（キャンセルなら null）
String askInput(final String title, final String label, final String initial, final int kind) {
  final String[] result = { null };
  final java.util.concurrent.CountDownLatch done = new java.util.concurrent.CountDownLatch(1);
  final android.app.Activity act = getActivity();
  if (act == null) return null;
  act.runOnUiThread(new Runnable() { public void run() {
    try {
      android.widget.LinearLayout box = dialogBox(act);
      if (label != null && label.length() > 0) box.addView(dialogLabel(act, label));
      final android.widget.EditText et = new android.widget.EditText(act);
      et.setText(initial == null ? "" : initial);
      int T = android.text.InputType.TYPE_CLASS_TEXT;
      if (kind == ASK_MULTI) {
        et.setInputType(T | android.text.InputType.TYPE_TEXT_FLAG_MULTI_LINE);
        et.setMinLines(4);
        et.setMaxLines(10);
        et.setGravity(android.view.Gravity.TOP | android.view.Gravity.START);
      } else if (kind == ASK_EMAIL) {
        et.setInputType(T | android.text.InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS);
        et.setSingleLine(true);
      } else if (kind == ASK_PASSWORD) {
        et.setInputType(T | android.text.InputType.TYPE_TEXT_VARIATION_PASSWORD);
        et.setSingleLine(true);
      } else {
        et.setInputType(T);
        et.setSingleLine(true);
      }
      et.setSelection(et.getText().length());
      box.addView(et);
      android.app.AlertDialog d = new android.app.AlertDialog.Builder(act)
        .setTitle(title)
        .setView(box)
        .setPositiveButton("OK", new android.content.DialogInterface.OnClickListener() {
          public void onClick(android.content.DialogInterface di, int which) { result[0] = et.getText().toString(); }
        })
        .setNegativeButton("キャンセル", null)
        .create();
      d.setOnDismissListener(new android.content.DialogInterface.OnDismissListener() {
        public void onDismiss(android.content.DialogInterface di) { done.countDown(); }
      });
      if (d.getWindow() != null) d.getWindow().setSoftInputMode(android.view.WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_VISIBLE);
      d.show();
      et.requestFocus();
    } catch (Exception e) {
      done.countDown();
    }
  }});
  try { done.await(); } catch (InterruptedException e) {}
  return result[0];
}

// 「はい / いいえ」で確認する（はい なら true）
boolean androidConfirm(final String title, final String message) {
  final boolean[] result = { false };
  final java.util.concurrent.CountDownLatch done = new java.util.concurrent.CountDownLatch(1);
  final android.app.Activity act = getActivity();
  if (act == null) return false;
  act.runOnUiThread(new Runnable() { public void run() {
    try {
      android.app.AlertDialog d = new android.app.AlertDialog.Builder(act)
        .setTitle(title)
        .setMessage(message)
        .setPositiveButton("はい", new android.content.DialogInterface.OnClickListener() {
          public void onClick(android.content.DialogInterface di, int which) { result[0] = true; }
        })
        .setNegativeButton("いいえ", null)
        .create();
      d.setOnDismissListener(new android.content.DialogInterface.OnDismissListener() {
        public void onDismiss(android.content.DialogInterface di) { done.countDown(); }
      });
      d.show();
    } catch (Exception e) {
      done.countDown();
    }
  }});
  try { done.await(); } catch (InterruptedException e) {}
  return result[0];
}

// いくつかの入力欄（文字 or 選択肢）を縦に並べたウィンドウ
class FormField {
  String label;
  String text = "";          // 文字の入力欄のとき
  String[] options = null;   // 選択肢のとき（null なら文字の入力欄）
  int selected = 0;
}

FormField textField(String label, String text) {
  FormField f = new FormField();
  f.label = label;
  f.text = text == null ? "" : text;
  return f;
}

FormField choiceField(String label, String[] options, int selected) {
  FormField f = new FormField();
  f.label = label;
  f.options = options;
  f.selected = constrain(selected, 0, options.length - 1);
  return f;
}

// OK なら true（入力された値は fields の text / selected に入る）
boolean androidForm(final String title, final FormField[] fields) {
  final boolean[] result = { false };
  final java.util.concurrent.CountDownLatch done = new java.util.concurrent.CountDownLatch(1);
  final android.app.Activity act = getActivity();
  if (act == null) return false;
  act.runOnUiThread(new Runnable() { public void run() {
    try {
      android.widget.LinearLayout box = dialogBox(act);
      final android.view.View[] views = new android.view.View[fields.length];
      for (int i = 0; i < fields.length; i++) {
        FormField f = fields[i];
        box.addView(dialogLabel(act, f.label));
        if (f.options == null) {
          android.widget.EditText et = new android.widget.EditText(act);
          et.setInputType(android.text.InputType.TYPE_CLASS_TEXT);
          et.setSingleLine(true);
          et.setText(f.text);
          views[i] = et;
        } else {
          android.widget.Spinner sp = new android.widget.Spinner(act);
          android.widget.ArrayAdapter<String> ad = new android.widget.ArrayAdapter<String>(act, android.R.layout.simple_spinner_dropdown_item, f.options);
          sp.setAdapter(ad);
          sp.setSelection(f.selected);
          views[i] = sp;
        }
        box.addView(views[i]);
      }
      android.widget.ScrollView sv = new android.widget.ScrollView(act);
      sv.addView(box);
      android.app.AlertDialog d = new android.app.AlertDialog.Builder(act)
        .setTitle(title)
        .setView(sv)
        .setPositiveButton("OK", new android.content.DialogInterface.OnClickListener() {
          public void onClick(android.content.DialogInterface di, int which) {
            for (int i = 0; i < fields.length; i++) {
              if (fields[i].options == null) fields[i].text = ((android.widget.EditText) views[i]).getText().toString();
              else fields[i].selected = ((android.widget.Spinner) views[i]).getSelectedItemPosition();
            }
            result[0] = true;
          }
        })
        .setNegativeButton("キャンセル", null)
        .create();
      d.setOnDismissListener(new android.content.DialogInterface.OnDismissListener() {
        public void onDismiss(android.content.DialogInterface di) { done.countDown(); }
      });
      d.show();
    } catch (Exception e) {
      done.countDown();
    }
  }});
  try { done.await(); } catch (InterruptedException e) {}
  return result[0];
}

// スマホの中のファイルを選んでもらう（キャンセルなら null）
final int PICK_FILE_REQUEST = 4711;
volatile android.net.Uri pickedUri = null;
volatile java.util.concurrent.CountDownLatch pickDone = null;

android.net.Uri androidPickFile() {
  final android.app.Activity act = getActivity();
  if (act == null) return null;
  pickedUri = null;
  final java.util.concurrent.CountDownLatch done = new java.util.concurrent.CountDownLatch(1);
  pickDone = done;
  act.runOnUiThread(new Runnable() { public void run() {
    try {
      android.content.Intent i = new android.content.Intent(android.content.Intent.ACTION_GET_CONTENT);
      i.setType("*" + "/" + "*");
      i.addCategory(android.content.Intent.CATEGORY_OPENABLE);
      act.startActivityForResult(android.content.Intent.createChooser(i, "挿入するファイルを選ぶ（10MB まで）"), PICK_FILE_REQUEST);
    } catch (Exception e) {
      done.countDown();
    }
  }});
  try { done.await(); } catch (InterruptedException e) {}
  return pickedUri;
}

// ファイルを選び終わると Android から呼ばれる
public void onActivityResult(int requestCode, int resultCode, android.content.Intent data) {
  if (requestCode != PICK_FILE_REQUEST) return;
  pickedUri = (resultCode == android.app.Activity.RESULT_OK && data != null) ? data.getData() : null;
  java.util.concurrent.CountDownLatch d = pickDone;
  if (d != null) d.countDown();
}

// ============================================================
//  フォント
//  【Android】スマホの標準フォントを使う（日本語もそのまま表示できる）
// ============================================================
String pickFont() {
  return "SansSerif";
}
