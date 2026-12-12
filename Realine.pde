/**
 * ============================================================
 *   「Real!ne」― 骨組み 【Android モード版】
 *   Processing 4.3.4 + Android Mode / 外部ライブラリ不要
 * ============================================================
 *  PC（Java モード）版 ver_1_8 から、Android で動くように書き換えたものです。
 *  主な違い:
 *    ・通信は java.net.http（Android に無い）ではなく HttpURLConnection
 *    ・入力ウィンドウ（Swing）の代わりに Android のダイアログ（AlertDialog）
 *    ・マウスカーソル・ホイール・キーボード操作は無し → タップとドラッグで操作
 *      （黒い透かしは「指が触れている間」に出ます）
 *    ・スマホの「戻る」で 1 つ前の画面へ（ログイン画面・ハブ画面ではアプリを閉じる）
 *    ・ログイン情報・メモ・AI の APIキーは、アプリ専用の保存場所（getFilesDir）に保存
 *    ・画面は全画面（fullScreen）。縦長のスマホでも、下の部品は画面の下端に合わせる
 *
 *  ★ 必ずやること:
 *    ・スケッチのフォルダ名とこのタブの名前を同じ「Realine」にする
 *    ・メニュー「Android」→「Sketch Permissions」で INTERNET にチェック
 * ============================================================
 *  いまできること:
 *    ・白背景＋黒文字のシンプルなログイン画面
 *    ・なかまSNS のアカウントでログイン（次回からは自動ログイン）
 *    ・ログイン後に「チャット」「メモ」「AI」を選ぶ画面
 *      （各機能の中身は ChatScreen / MemoScreen / AIScreen に作っていく）
 *    ・グループチャット（メンバー全員で 1 つの部屋。機能は ChatAPI.pde タブ。使い方は CHAT_API.md）
 *      相手のメッセージをクリックで「！」のリアクション（事前に chat_reactions.sql を実行）
 *    ・3 つのボタンのアイコンは data/icon_chat.png / icon_memo.png / icon_AI.png の画像を表示
 *      （画像が無いときは Processing の図形で描画。drawChatButton / drawMemoButton / drawAIButton）
 *    ・ログイン画面のタイトルロゴは data/titleLogo.png を置くと表示
 *    ・メモ（テキスト・フォルダ。MemoScreen.pde / MemoAPI.pde タブ）
 *      Supabase は使わず、このパソコンの中にログインしたユーザーごとに保存
 *
 *  準備:
 *    下の SUPABASE_URL / SUPABASE_KEY を index.html と同じ値に、
 *    WEB_URL を Netlify のなかまSNS の URL に書き換えて実行。
 *
 *  ログイン画面の操作:
 *    入力欄をタップすると入力ウィンドウが開きます（日本語・貼り付けもOK）
 * ============================================================
 */

// 【Android】java.net.http などの import は使わない（Android に無いため）

// ===================== ★ 設定 =====================
final String APP_NAME     = "Real!ne";   // ← 決まったらここを変える
final String SUPABASE_URL = "https://vgmdqikboftwnhomtbci.supabase.co";
final String SUPABASE_KEY = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InZnbWRxaWtib2Z0d25ob210YmNpIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY0NTIzMjYsImV4cCI6MjExMjAyODMyNn0.K8Cer4JUs7qDNsk3aYEJN6eQFOa7W0vf0o-M1qMYmmU";
final String WEB_URL      = "https://teal-pegasus-f8356d.netlify.app";  // 新規登録はWeb版で
final boolean AUTO_LOGIN  = true;   // false にすると毎回ログイン画面から（チームでテストするときに便利）
// ===================================================

// 色
final color INK = #111111, PAPER = #FFFFFF, GRAY = #8A8A8A, LIGHT = #E6E6E6, GREEN = #4BAF7D;

// ===================== ★ グリッド（画面を 横9 × 縦16 の正方形のマスに分けた目盛り） =====================
//  size() を変えても同じ見た目になるように、座標や大きさはすべてこの目盛りで指定しています。
//    g(n) … 1 = 1マスの大きさ（width / 9 = height / 16）。位置・幅・高さ・文字・線の太さ、すべてこれ1つ
//  例：630×1120 のとき g(1) = 70px、g(4.5) = 画面の横の中央、g(8) = 画面の縦の中央
//  ※ 画面は 9:16 にしてください。比率がずれた場合は、はみ出さないよう小さいほうのマスに合わせます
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
PImage titleLogoImg,// アプリのタイトルロゴ（ログイン画面の上。data/titleLogo.png）
       chatImg,     // チャットアイコン
       memoImg,     // メモアイコン
       AIImg,       // AIアイコン
       sendImg,     // チャットの送信（紙飛行機）アイコン
       bangImg;     // チャットの「！」リアクションのアイコン（data/icon_bang.png）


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
  String bold = pickBoldFont();   // 【Android】太字のフォント
  fTitle = createFont(bold, g(0.5), true);      // 0.5マス
  fBold  = createFont(bold, g(0.2), true);      // 0.2マス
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

boolean imgRetried = false;   // 【Android】画像の読み込みをやり直したか

void draw() {
  background(PAPER);
  // 【Android】起動直後に画像が読めなかったときは、少し待ってから 1 回だけ読み直す
  if (!imgRetried && frameCount > 5) {
    imgRetried = true;
    if (titleLogoImg == null || chatImg == null || memoImg == null || AIImg == null || sendImg == null || bangImg == null) loadImg();
  }
  if (backRequested) { backRequested = false; screen.onBack(); }
  screen.draw();
}

// 【Android】マウスカーソルは無いので、何もしない（PC版と同じ書き方のまま使えるように残してある）
final int ARROW = 0, TEXT = 2, HAND = 12;
void setCursor(int c) {}

// ---- 触れたときの黒い透かし（【Android】指が触れている間、押せる場所に重ねる） ----
final int HOVER_SHADE = 50;   // 透かしの濃さ（0〜255。歯車アイコンと同じ 50）
void shadeRect(float x, float y, float w, float h, float r) { noStroke(); fill(INK, HOVER_SHADE); rect(x, y, w, h, r); }
void shadeRect(float x, float y, float w, float h, float tl, float tr, float br, float bl) { noStroke(); fill(INK, HOVER_SHADE); rect(x, y, w, h, tl, tr, br, bl); }
void shadeCircle(float cx, float cy, float d) { noStroke(); fill(INK, HOVER_SHADE); ellipse(cx, cy, d, d); }

// ---- 一番下までスクロールするボタン（チャット・AI の右下）。newDot が true なら緑の点（新着あり） ----
Rect drawScrollDownButton(float cx, float cy, boolean newDot) {
  float d = g(0.9);
  boolean h = dist(mouseX, mouseY, cx, cy) < d / 2;
  if (h) setCursor(HAND);
  noStroke();
  fill(INK);
  ellipse(cx + g(0.05), cy + g(0.05), d, d);   // 影
  fill(PAPER);
  ellipse(cx, cy, d, d);
  stroke(INK);
  strokeWeight(g(0.05));
  float s = g(0.17);
  line(cx - s, cy - s * 0.4, cx, cy + s * 0.6);   // 下向きの矢印
  line(cx, cy + s * 0.6, cx + s, cy - s * 0.4);
  noStroke();
  if (newDot) { fill(GREEN); ellipse(cx + d * 0.35, cy - d * 0.35, g(0.25), g(0.25)); }
  if (h) shadeCircle(cx, cy, d);
  return new Rect().set(cx - d / 2, cy - d / 2, d, d);
}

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
  volatile boolean asking = false;   // 【Android】入力ウィンドウを出しているとき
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
    float slide = (1 - e) * g(0.25);               // 開いたときに少し下から浮かび上がる

    // アプリのタイトルロゴ（data/titleLogo.png。下線もロゴの画像に含まれている）
    if (titleLogoImg != null) {
      float sc = min(g(6) / titleLogoImg.width, g(3) / titleLogoImg.height);   // 横 6 マスに収める
      float lw = titleLogoImg.width * sc, lh = titleLogoImg.height * sc;
      tint(255, 255 * e);
      image(titleLogoImg, cx - lw / 2, g(4.9) - lh + slide, lw, lh);   // 下線が上から約4.9マス目に来るように
      noTint();
    } else {
      // 画像がないときは文字と下線で表示
      textFont(fTitle);
      textAlign(CENTER, BASELINE);
      fill(INK, 255 * e);
      text(APP_NAME, cx, g(4.4) + slide);
      stroke(INK, 255 * e);
      strokeWeight(g(0.025));
      float lineW = g(6) * e;
      line(cx - lineW / 2, g(4.9) + slide, cx + lineW / 2, g(4.9) + slide);
      noStroke();
    }

    float top = g(5.3) + slide;                     // 入力欄などはここから下（上から約5.3マス目）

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
    if (rShow.hit(mouseX, mouseY)) { setCursor(HAND); shadeRect(rShow.x, rShow.y, rShow.w, rShow.h, g(0.05)); }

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
    if (hl) setCursor(HAND);
    noStroke();
    fill(busy ? GRAY : INK);
    rect(rLogin.x, rLogin.y + (hl ? g(0.0125) : 0), rLogin.w, rLogin.h, g(0.05));
    fill(PAPER);
    textFont(fBold);
    textAlign(CENTER, CENTER);
    text(busy ? "ログイン中" + dots() : "ログイン", cx, rLogin.y + rLogin.h / 2 - g(0.0125) + (hl ? g(0.0125) : 0));
    if (hl) shadeRect(rLogin.x, rLogin.y + g(0.0125), rLogin.w, rLogin.h, g(0.05));

    // 新規登録ボタン（白・枠線）
    rSignup.set(fx, by + g(0.85), fw, g(0.65));
    boolean hs = rSignup.hit(mouseX, mouseY);
    if (hs) setCursor(HAND);
    fill(PAPER);
    stroke(INK);
    strokeWeight(g(0.01875));
    rect(rSignup.x, rSignup.y, rSignup.w, rSignup.h, g(0.05));
    noStroke();
    fill(INK);
    text("新規登録", cx, rSignup.y + rSignup.h / 2 - g(0.0125));
    if (hs) shadeRect(rSignup.x, rSignup.y, rSignup.w, rSignup.h, g(0.05));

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
    if (rSignup.hit(mouseX, mouseY)) { openUrl(WEB_URL); return; }   // 【Android】ブラウザで開く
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
  String txt = readTextFile(f);   // 【Android】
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

    // ---- 上のバー：設定の歯車 ----
    fill(GREEN);
    rect(0,0,width, g(1));
    // 設定（歯車）
    rGear.set(g(8.175), g(0.25), g(0.55), g(0.55));
    boolean hg = rGear.hit(mouseX, mouseY);
    if (hg) setCursor(HAND);
    gearSpin += hg ? (PI-gearSpin)*0.2 : (0-gearSpin)*0.2;
    drawGear(rGear.x + g(0.275), rGear.y + g(0.275), g(0.25), gearSpin, hg);
    // ---- 3 つの機能ボタン（すべて Processing の図形で描く） ----
    float bw = g(7.5);       // ボタンの横幅（左右に 0.75マスずつ余白）
    float bh = g(2.5);       // ボタンの高さ
    float gap = g(1);      // ボタンどうしの間隔
    float total = bh * 3 + gap * 2;
    float areaTop = g(5), areaBottom = g(15);   // ボタンを置ける範囲
    float y = max(areaTop + g(0.25), (areaTop + areaBottom) / 2 - total / 2);   // 縦方向の中央にそろえる

    // 画面名（上のバーと 1 つ目のボタンのあいだの、空いているところの中央）
    fill(GREEN, 255 * constrain(appear * 1.7, 0, 1));
    textFont(fTitle);
    textSize(g(1));
    textAlign(CENTER, CENTER);
    text("-ホーム-", g(4.5), (g(1) + y) / 2);

    for (int i = 0; i < 3; i++) {
      float d = constrain(appear * 1.7 - i * 0.18, 0, 1);
      float ease = 1 - pow(1 - d, 3);
      Rect r = rows[i].set((width - bw) / 2, y + (1 - ease) * g(0.225), bw, bh);
      boolean h = r.hit(mouseX, mouseY);
      if (h) setCursor(HAND);

      if (i == 0) drawChatButton(r, h, ease);
      else if (i == 1) drawMemoButton(r, h, ease);
      else drawAIButton(r, h, ease);
      if (h) {   // ホバー中は黒い透かし（押し込まれた位置に合わせる）
        float push = mousePressed ? g(0.075) : g(0.0375);
        shadeRect(r.x + push, r.y + push, r.w, r.h, g(0.2));
      }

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
  //    h      … マウスが乗っていれば true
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
      buttonText(r, "チャット", "「！」の瞬間すぐに共有", push, ease);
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
    buttonText(r, "チャット", "「！」の瞬間すぐに共有", push, ease);
    buttonArrow(r, h, push, ease);
  }

  // ---- メモ：「！」が書かれた紙のアイコン ----
  void drawMemoButton(Rect r, boolean h, float ease) {
    float push = buttonFrame(r, h, ease);
    float ix = r.x + g(0.775) + push, iy = r.y + r.h / 2 + push;
    float tilt = h ? sin(frameCount * 0.15) * 0.06 : 0;      // 乗せると紙が揺れる

    // 画像（data/icon_memo.png）があれば画像を表示。無ければ下の図形で描く
    if (drawIcon(memoImg, ix, iy, tilt, 1, ease)) {
      buttonText(r, "メモ", "データとして「！」を残す", push, ease);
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
    buttonText(r, "メモ", "データとして「！」を残す", push, ease);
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
      buttonText(r, "AI", "データとして「！」を残す", push, ease);
      buttonArrow(r, h, push, ease);
      return;
    }

    noStroke();
    fill(INK, 255 * ease);
    sparkle(ix - g(0.05), iy + g(0.05), g(0.325) * pulse);
    sparkle(ix + g(0.25), iy - g(0.225), g(0.1375) / pulse);
    buttonText(r, "AI", "データとして「！」を残す", push, ease);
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

// 画像を読み込む（data フォルダの logo / icon_chat / icon_memo / icon_AI。無ければ null）
// 毎フレーム拡大縮小すると重くなるので、読み込んだときに 1 回だけ表示サイズに縮めておく
void scaleImg(PImage Img, float scw, float sch) {
  if (Img != null) {
    float sc = min(1, min(scw / Img.width, sch / Img.height));   // 画像の比率を変える
    if (sc < 1) Img.resize(max(1, round(Img.width * sc)), max(1, round(Img.height * sc)));  // 倍率が1未満なら、画像そのものを縮める
  }
}

void loadImg() {
  titleLogoImg = loadIfExists("titleLogo");
  scaleImg(titleLogoImg, g(6), g(3));
  chatImg = loadIfExists("icon_chat");
  scaleImg(chatImg, g(1), g(1));
  memoImg = loadIfExists("icon_memo");
  scaleImg(memoImg, g(1), g(1));
  AIImg = loadIfExists("icon_AI");
  scaleImg(AIImg, g(1), g(1));
  sendImg = loadIfExists("icon_send");
  scaleImg(sendImg, g(0.9), g(0.9));
  bangImg = loadIfExists("icon_bang");
  scaleImg(bangImg, g(0.4), g(0.4));
}

// 【Android】data フォルダの画像は、アプリの中（assets）に入る
//  ・名前の大文字・小文字の違い（icon_chat.PNG など）も見つける
//  ・Android の BitmapFactory で直接読み込む（うまくいかないときは loadImage でもう一度）
//  ・一覧が取れなかったときは覚えておかず、次に呼ばれたときにもう一度調べる
String[] assetList = null;
PImage loadIfExists(String base) {
  android.content.res.AssetManager am = null;
  try {
    am = getActivity().getAssets();
    if (assetList == null || assetList.length == 0) assetList = am.list("");
  } catch (Throwable e) {
    assetList = null;
  }
  String[] exts = {".png", ".jpg", ".jpeg", ".webp"};
  // 1) assets の中から、名前が合うファイルを探して BitmapFactory で読む
  if (am != null && assetList != null) {
    for (String e : exts) {
      for (String a : assetList) {
        if (!a.equalsIgnoreCase(base + e)) continue;
        PImage im = loadAssetImage(am, a, 2048);
        if (im != null) return im;
        try {   // 読めなければ Processing の loadImage でも試す
          im = loadImage(a);
          if (im != null && im.width > 0) return im;
        } catch (Throwable ex) {}
      }
    }
  }
  // 2) 一覧が取れなかったときなどは、名前をそのまま loadImage で試す
  for (String e : exts) {
    try {
      PImage im = loadImage(base + e);
      if (im != null && im.width > 0) return im;
    } catch (Throwable ex) {}
  }
  return null;
}

// assets の画像を読み込んで PImage にする（大きすぎる画像は、長い辺が maxSide くらいになるよう縮める）
PImage loadAssetImage(android.content.res.AssetManager am, String name, int maxSide) {
  java.io.InputStream in = null;
  try {
    android.graphics.BitmapFactory.Options o = new android.graphics.BitmapFactory.Options();
    o.inJustDecodeBounds = true;
    in = am.open(name);
    android.graphics.BitmapFactory.decodeStream(in, null, o);
    in.close();
    in = null;
    if (o.outWidth <= 0 || o.outHeight <= 0) return null;
    int sample = 1;
    while (max(o.outWidth, o.outHeight) / (sample * 2) >= maxSide) sample *= 2;
    android.graphics.BitmapFactory.Options o2 = new android.graphics.BitmapFactory.Options();
    o2.inSampleSize = sample;
    o2.inPreferredConfig = android.graphics.Bitmap.Config.ARGB_8888;   // 透明な部分もそのまま
    in = am.open(name);
    android.graphics.Bitmap bmp = android.graphics.BitmapFactory.decodeStream(in, null, o2);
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
  } finally {
    try { if (in != null) in.close(); } catch (Exception e) {}
  }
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
  
  /*
  if(rot >= HALF_PI) {
    fill(GREEN, 100);
    rect(-g(0.5), -g(0.5), g(1), -g(0.5));
    pushMatrix();
    scale(-1, -1);
    textSize(g(0.25)); textAlign(CENTER, CENTER); fill(PAPER);
    text("設定", g(0.5), g(0.5), -g(1), g(0.5));
    popMatrix();
  }
  */
  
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
    if (hb) setCursor(HAND);
    stroke(INK);
    strokeWeight(g(0.03125));
    float bx = g(0.375) - (hb ? g(0.0375) : 0), by = g(0.681);
    line(bx, by, bx + g(0.225), by);
    line(bx, by, bx + g(0.1), by - g(0.1));
    line(bx, by, bx + g(0.1), by + g(0.1));
    noStroke();
    if (hb) shadeCircle(g(0.5), g(0.68), g(0.7));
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

  void onBack() { go(hubScreen); }   // 【Android】「戻る」でハブへ（PC版の ESC の代わり）
}

// チャット画面（ChatScreen）は ChatScreen.pde タブにあります

// 【Android】マウスホイールは無いので、各画面の mouseDragged（指でドラッグ）でスクロールする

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

    rLogout.set(x, g(14.222), w, g(0.65));   // 下から約1.8マスの位置
    boolean h = rLogout.hit(mouseX, mouseY);
    if (h) setCursor(HAND);
    fill(INK);
    rect(rLogout.x + g(0.0625), rLogout.y + g(0.0625), rLogout.w, rLogout.h, g(0.025));
    fill(PAPER);
    stroke(INK); strokeWeight(g(0.03125));
    rect(rLogout.x, rLogout.y, rLogout.w, rLogout.h, g(0.025));
    noStroke();
    fill(INK);
    textFont(fBold);
    textAlign(CENTER, CENTER);
    text("ログアウト", rLogout.x + rLogout.w / 2, rLogout.y + rLogout.h / 2 - g(0.0125));
    if (h) shadeRect(rLogout.x, rLogout.y, rLogout.w, rLogout.h, g(0.025));

    // すべての端末からログアウト（ほかの PC に残ったログインも無効にする）
    rLogoutAll.set(x, g(13.3), w, g(0.6));
    boolean h2 = rLogoutAll.hit(mouseX, mouseY);
    if (h2) setCursor(HAND);
    textFont(fSmall);
    fill(h2 ? INK : GRAY);
    text("すべての端末からログアウト", rLogoutAll.x + rLogoutAll.w / 2, rLogoutAll.y + rLogoutAll.h / 2);
    if (h2) shadeRect(rLogoutAll.x, rLogoutAll.y, rLogoutAll.w, rLogoutAll.h, g(0.05));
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
// ============================================================
// 【Android】文字の入力は、タップで開く入力ウィンドウで行う（LoginScreen.edit）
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
    if (hit(mouseX, mouseY)) setCursor(TEXT);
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
      text("タップして入力", x + g(0.175), y + h / 2 - g(0.0125));   // 【Android】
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
  if (r.status == -1) return "通信できませんでした";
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
    if (AUTO_LOGIN) writeTextFile(sessionFile(), refreshToken + "\n" + lastEmail);   // 【Android】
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

// ログイン情報の保存場所：【Android】アプリ専用の保存場所（ほかのアプリからは読めない）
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
// 【Android】通信は必ず別スレッドから呼ぶ（draw() などから直接呼ぶと Android ではエラーになる）
ApiResult request(String method, String path, String json, String prefer) {
  ensureToken();
  ApiResult r = requestOnce(method, path, json, prefer, true);
  if (r.status == 401 && refreshSession()) r = requestOnce(method, path, json, prefer, true);
  return r;
}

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
// 太字（スマホに Roboto-Bold があれば使う。無ければふつうの太さ。日本語の文字はスマホが自動で補う）
String pickBoldFont() {
  try {
    for (String f : PFont.list()) if (f.equals("Roboto-Bold")) return f;
  } catch (Exception e) {}
  return pickFont();
}
