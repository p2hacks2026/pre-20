/**
 *82行目にgeminiAPIキーを書き込むことで使用可能
 *
 * ============================================================
 *  AIAPI.pde ― AI（Gemini）との壁打ちチャットの「機能」だけのタブ（見た目は AIScreen.pde）
 * ============================================================
 *  ・Google の Gemini API を使います。APIキーは「使う人が自分のキー」を入れます
 *  ・APIキーはスケッチには書きません。【Android】アプリ専用の保存場所（getFilesDir）に保存します
 *        gemini_key.txt（性格は ai_mode.txt）
 *    （アプリを消すと一緒に消えます。ほかのアプリからは読めません）
 *    → AI 画面の「APIキーを設定する」から入力できます
 *  ・通信は裏側（別スレッド）で行うので、画面は止まりません
 *  ・直近の会話（AI_MAX_HISTORY 件）を一緒に送るので、話の流れを覚えて答えます
 *
 *  よく使うもの:
 *    ai.hasKey()            APIキーが設定されていれば true
 *    ai.saveKey("…")        APIキーを保存
 *    ai.send("こんにちは")   AI に送る（答えは自動で一覧に入る）
 *    ai.getMessages()       会話の一覧（古い → 新しい）
 *    ai.thinking            AI が考えている間は true
 *    ai.reset()             会話をリセット（AI も話の流れを忘れる）
 *    ai.getMode()           いまの性格（0 = エージェント / 1 = 先生 / 2 = 講師）
 *    ai.setMode(番号)        性格を切り替える（このスマホに保存され、次に起動しても同じ）
 *  【Android】保存場所・ファイルの読み書きを Android 用に変えています（通信は前から HttpURLConnection）
 * ============================================================
 */

AIService ai = new AIService();

// ===================== ★ AI の設定 =====================
final String AI_MODEL = "gemini-3.5-flash-lite";   // 使うモデル（エラーになるときは Google AI Studio で名前を確認）
final int    AI_MAX_HISTORY = 10;                  // 一緒に送る直近の会話の数（自分＋AI の合計）
// どの性格でも共通の指示（会話の流れ）
final String AI_SYSTEM_PROMPT = "これまでの会話の流れを踏まえて答えてください。";
// どの性格でも共通の指示（書き方）
final String AI_FORMAT_RULE =
  "スマホやパソコンの小さな画面で読むので、マークダウン記法（**や#など）は使わず、短い段落のプレーンテキストで答えてください。";

// ---------- ★ AI の性格（右上の「⋮」メニューで選べる） ----------
final String[] AI_MODE_NAMES = {"エージェントモード", "先生モード", "初恋の近所のお兄さんモード"};
final String[] AI_MODE_DESCS = {"答えを率直に返す", "その都度ヒントを出して導く", "最小限のヒントで考える力を養う"};
final String[] AI_MODE_PROMPTS = {
  // エージェントモード：答えを率直に
  "あなたは有能なアシスタントです。質問や相談には、結論から率直かつ具体的に答えてください。"
  + "答えや手順をそのまま示してかまいません。余計な前置きや、質問の返しはしないでください。",
  // 先生モード：その都度ヒント
  "あなたは親切な先生です。答えをすぐに全部は言わず、相手が自分で一歩ずつ進められるよう、その都度ヒントを出して導いてください。"
  + "相手が詰まっているようなら、前より一段具体的なヒントを出してください。相手が考えた内容は具体的にほめてください。",
  // 初恋の近所のお兄さんモード：最小限のヒントだけ
  "あなたは10年ぶりに再会した質問者に家庭教師を頼まれた考える力を育てる講師です。答えや解き方そのものは教えず、考えるきっかけになる最小限のヒントか問いかけを1つだけ返してください。"
  + "相手が答えを求めても、強めの口調で突き放してください。語尾はすべて「だぜ。」でお願いします。もし、質問者が弱音を吐いたら、「涙はお前に似合わない。」と返してください。問いに対する答えを導き出したら「よしよし。偉いぞ。」と返してください。"
};
final int AI_DEFAULT_MODE = 1;   // 最初は先生モード
// ======================================================

// ---------- 会話の 1 件 ----------
class AIMessage {
  boolean mine;       // 自分が送ったものなら true、AI の答えなら false
  String text;        // 本文
  String time;        // 表示用の時刻 "15:42"
  boolean error;      // エラーのお知らせなら true（AI の答えではない）
  float anim = 0;     // 演出用の自由な変数（新しいものは 0 から）
  int mode = -1;      // AI の答えなら、答えたときの性格（アイコンの切り替えに使う。-1 = 指定なし）

  AIMessage(boolean mine, String text, boolean error) {
    this.mine = mine;
    this.text = text;
    this.error = error;
    this.time = nf(hour(), 2) + ":" + nf(minute(), 2);
  }
}

// ---------- 本体 ----------
class AIService {
  // ---- 状態（読むだけにしてください） ----
  volatile boolean thinking = false;   // AI が考えている間は true
  volatile int version = 0;            // 会話が増えるたびに +1（スクロールの合図などに）

  private final Object lock = new Object();
  private ArrayList<AIMessage> messages = new ArrayList<AIMessage>();   // 画面に出す会話
  private JSONArray history = new JSONArray();                          // AI に送る会話（直近だけ）
  private volatile String apiKey = null;                                // 使う場合は自分でここにgeminiAPIを書いてください
  private volatile int generation = 0;                                  // リセットするたびに +1
  private volatile int mode = -1;                                       // AI の性格（-1 = まだファイルを読んでいない）

  // ================= APIキー =================

  // 【Android】アプリ専用の保存場所
  java.io.File keyFile() {
    return new java.io.File(getActivity().getFilesDir(), "gemini_key.txt");
  }

  boolean hasKey() {
    if (apiKey == null) {
      apiKey = "";
      try {
        String txt = readTextFile(keyFile());   // 【Android】メインタブの readTextFile を使う
        if (txt != null) apiKey = txt.trim();
      } catch (Exception e) {}
    }
    return apiKey.length() > 0;
  }

  /** APIキーを保存する（空なら何もしない） */
  void saveKey(String key) {
    if (key == null) return;
    String k = key.trim();
    if (k.length() == 0) return;
    writeTextFile(keyFile(), k);   // 【Android】メインタブの writeTextFile を使う
    apiKey = k;
  }

  /** 保存したAPIキーを消す */
  void clearKey() {
    try { keyFile().delete(); } catch (Exception e) {}
    apiKey = "";
  }

  // ================= 性格 =================

  // 【Android】アプリ専用の保存場所
  java.io.File modeFile() {
    return new java.io.File(getActivity().getFilesDir(), "ai_mode.txt");
  }

  /** いまの性格（0 = エージェント / 1 = 先生 / 2 = 講師） */
  int getMode() {
    if (mode < 0) {
      int m = AI_DEFAULT_MODE;
      try {
        String txt = readTextFile(modeFile());   // 【Android】
        if (txt != null && txt.trim().length() > 0) m = Integer.parseInt(txt.trim());
      } catch (Exception e) {}
      mode = (m >= 0 && m < AI_MODE_NAMES.length) ? m : AI_DEFAULT_MODE;
    }
    return mode;
  }

  /** 性格を切り替える（次に送るメッセージから反映。会話の一覧にお知らせを出す） */
  void setMode(int m) {
    if (m < 0 || m >= AI_MODE_NAMES.length || m == getMode()) return;
    mode = m;
    writeTextFile(modeFile(), str(m));   // 【Android】
    addMessage(new AIMessage(false, AI_MODE_NAMES[m] + "に切り替えました", true));
  }

  /** AI に渡す指示（共通の指示 ＋ 性格 ＋ 書き方） */
  String systemPrompt() {
    return AI_SYSTEM_PROMPT + AI_MODE_PROMPTS[getMode()] + AI_FORMAT_RULE;
  }

  // ================= 会話 =================

  /** 会話の一覧（古い → 新しい）。コピーを返すので draw() で毎回呼んでOK */
  ArrayList<AIMessage> getMessages() {
    synchronized (lock) { return new ArrayList<AIMessage>(messages); }
  }

  /** AI に送る（空文字や、考えている途中は無視） */
  void send(String text) {
    if (text == null || thinking) return;
    final String t = text.trim();
    if (t.length() == 0) return;
    if (!hasKey()) { addMessage(new AIMessage(false, "APIキーが設定されていません", true)); return; }
    addMessage(new AIMessage(true, t, false));
    thinking = true;
    final int gen = generation;
    final int md = getMode();   // 送ったときの性格（答えのアイコンに使う）
    new Thread(new Runnable() { public void run() {
      String reply = null, err = null;
      try {
        reply = callGemini(t);
      } catch (Exception e) {
        err = e.getMessage();
      }
      if (gen != generation) return;   // 途中でリセットされたら捨てる
      if (reply != null) {
        AIMessage a = new AIMessage(false, reply, false);
        a.mode = md;   // あとで性格を切り替えても、この答えのアイコンは変わらない
        addMessage(a);
      }
      else addMessage(new AIMessage(false, err != null ? err : "エラーが起きました", true));
      thinking = false;
    }}).start();
  }

  /** 会話をリセットする（AI も話の流れを忘れる） */
  void reset() {
    synchronized (lock) {
      messages = new ArrayList<AIMessage>();
      history = new JSONArray();
    }
    generation++;
    thinking = false;
    version++;
  }

  // ================= ここから下は内部の処理 =================

  private void addMessage(AIMessage m) {
    synchronized (lock) {
      messages.add(m);
      while (messages.size() > 200) messages.remove(0);
    }
    version++;
  }

  private JSONObject messageObj(String role, String text) {
    JSONObject part = new JSONObject();
    part.setString("text", text);
    JSONArray parts = new JSONArray();
    parts.append(part);
    JSONObject content = new JSONObject();
    content.setString("role", role);
    content.setJSONArray("parts", parts);
    return content;
  }

  // 直近だけ残す（最初は必ず自分の発言から始まるようにする）※ lock の中から呼ぶ
  private void trimHistory() {
    while (history.size() > AI_MAX_HISTORY) history.remove(0);
    while (history.size() > 0 && history.getJSONObject(0).getString("role").equals("model")) history.remove(0);
  }

  // 送ったけれど答えが返ってこなかった発言を、AI に送る会話から取り除く ※ lock の中から呼ぶ
  private void undoLastUser() {
    int n = history.size();
    if (n > 0 && history.getJSONObject(n - 1).getString("role").equals("user")) history.remove(n - 1);
  }

  private String callGemini(String userText) throws Exception {
    // 送る会話を用意（今回の発言を足して、直近だけにする）
    JSONArray contents;
    synchronized (lock) {
      history.append(messageObj("user", userText));
      trimHistory();
      contents = parseJSONArray(history.toString());   // 通信中に書き換わらないようコピー
    }

    JSONObject sysPart = new JSONObject();
    sysPart.setString("text", systemPrompt());   // いまの性格に合わせた指示
    JSONArray sysParts = new JSONArray();
    sysParts.append(sysPart);
    JSONObject sys = new JSONObject();
    sys.setJSONArray("parts", sysParts);

    JSONObject body = new JSONObject();
    body.setJSONArray("contents", contents);
    body.setJSONObject("systemInstruction", sys);

    // 通信（APIキーは URL ではなくヘッダーで送る）
    String endpoint = "https://generativelanguage.googleapis.com/v1beta/models/" + AI_MODEL + ":generateContent";
    java.net.HttpURLConnection conn = null;
    int status;
    String res;
    try {
      conn = (java.net.HttpURLConnection) new java.net.URL(endpoint).openConnection();
      conn.setConnectTimeout(10000);
      conn.setReadTimeout(60000);
      conn.setRequestMethod("POST");
      conn.setRequestProperty("Content-Type", "application/json; charset=UTF-8");
      conn.setRequestProperty("x-goog-api-key", apiKey);
      conn.setDoOutput(true);
      byte[] out = body.toString().getBytes("UTF-8");
      java.io.OutputStream os = conn.getOutputStream();
      os.write(out);
      os.close();

      status = conn.getResponseCode();
      java.io.InputStream is = (status >= 200 && status < 300) ? conn.getInputStream() : conn.getErrorStream();
      res = readStream(is);
    } catch (Exception e) {
      synchronized (lock) { undoLastUser(); }
      throw new Exception("通信できませんでした（インターネットの接続を確認してください）");
    } finally {
      if (conn != null) conn.disconnect();
    }

    if (status < 200 || status >= 300) {
      synchronized (lock) { undoLastUser(); }
      throw new Exception(errorText(status, res));
    }

    // 答えを取り出す（parts が複数に分かれていることもあるので、つなげる）
    String reply = "";
    try {
      JSONObject j = parseJSONObject(res);
      JSONArray parts = j.getJSONArray("candidates").getJSONObject(0).getJSONObject("content").getJSONArray("parts");
      StringBuilder sb = new StringBuilder();
      for (int i = 0; i < parts.size(); i++) {
        JSONObject p = parts.getJSONObject(i);
        if (p.hasKey("text")) sb.append(p.getString("text"));
      }
      reply = sb.toString().trim();
    } catch (Exception e) {
      reply = "";
    }
    if (reply.length() == 0) {
      synchronized (lock) { undoLastUser(); }
      throw new Exception("AI が答えを返しませんでした（別の言い方で送ってみてください）");
    }

    synchronized (lock) {
      history.append(messageObj("model", reply));
      trimHistory();
    }
    return cleanText(reply);
  }

  private String readStream(java.io.InputStream is) throws Exception {
    if (is == null) return "";
    java.io.BufferedReader br = new java.io.BufferedReader(new java.io.InputStreamReader(is, "UTF-8"));
    StringBuilder sb = new StringBuilder();
    String line;
    while ((line = br.readLine()) != null) sb.append(line).append("\n");
    br.close();
    return sb.toString();
  }

  // エラーを日本語にする
  private String errorText(int status, String res) {
    String msg = "";
    try {
      JSONObject j = parseJSONObject(res);
      if (j != null && j.hasKey("error")) msg = j.getJSONObject("error").getString("message", "");
    } catch (Exception e) {}
    if (status == 400 && msg.toLowerCase().contains("api key")) return "APIキーが正しくありません（設定し直してください）";
    if (status == 401 || status == 403) return "APIキーが使えません（キーと、Gemini API が有効か確認してください）";
    if (status == 404) return "モデルが見つかりません（AIAPI.pde の AI_MODEL を確認してください）";
    if (status == 429) return "短い時間に使いすぎました。少し待ってから送ってください";
    if (status >= 500) return "AI のサーバーが混み合っています。少し待ってから送ってください";
    return "エラー（" + status + "）" + (msg.length() > 0 ? "：" + msg : "");
  }

  // 念のため、よく混ざるマークダウンの記号を取り除く
  private String cleanText(String s) {
    StringBuilder sb = new StringBuilder();
    for (String line : s.split("\n", -1)) {
      String l = line.replace("**", "").replace("__", "");
      String t = l.trim();
      if (t.startsWith("#")) l = t.replaceAll("^#+\\s*", "");
      else if (t.startsWith("* ") || t.startsWith("- ")) l = "・" + t.substring(2);
      sb.append(l).append("\n");
    }
    return sb.toString().trim();
  }
}
