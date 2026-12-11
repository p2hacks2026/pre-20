/**
 *実行前に60行目のapiKeyに自身のgeminiAPIのAPIキーを入れると使えるようになります
 *
 * ============================================================
 *  AIAPI.pde ― AI（Gemini）との壁打ちチャットの「機能」だけのタブ（見た目は AIScreen.pde）
 * ============================================================
 *  ・Google の Gemini API を使います。APIキーは「使う人が自分のキー」を入れます
 *  ・【Android】APIキーは、AI 画面の「APIキーを設定する」から入力すると、
 *    アプリ専用の保存場所（ほかのアプリからは見えない）の gemini_key.txt に保存されます
 *    ※ 下の apiKey に直接書いた場合は、そのキーが使われます（書いたキーはアプリの中に入るので、
 *      アプリ（APK）を人に渡すと、キーも一緒に渡ります）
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
 * ============================================================
 */

AIService ai = new AIService();

// ===================== ★ AI の設定 =====================
final String AI_MODEL = "gemini-3.5-flash-lite";   // 使うモデル（エラーになるときは Google AI Studio で名前を確認）
final int    AI_MAX_HISTORY = 10;                  // 一緒に送る直近の会話の数（自分＋AI の合計）
final String AI_SYSTEM_PROMPT =
  "あなたは創造的な壁打ち相手です。これまでの会話の流れを踏まえ、相手の考えを整理し、簡潔に答えたあと、視点を広げる質問を1つ返してください。"
  + "スマホやパソコンの小さな画面で読むので、マークダウン記法（**や#など）は使わず、短い段落のプレーンテキストで答えてください。";
// ======================================================

// ---------- 会話の 1 件 ----------
class AIMessage {
  boolean mine;       // 自分が送ったものなら true、AI の答えなら false
  String text;        // 本文
  String time;        // 表示用の時刻 "15:42"
  boolean error;      // エラーのお知らせなら true（AI の答えではない）
  float anim = 0;     // 演出用の自由な変数（新しいものは 0 から）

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
  private volatile String apiKey = null;                                //自身のgeminiAPIのAPIキーをここに入れる
  private volatile int generation = 0;                                  // リセットするたびに +1

  // ================= APIキー =================

  // 【Android】アプリ専用の保存場所
  java.io.File keyFile() {
    return new java.io.File(getActivity().getFilesDir(), "gemini_key.txt");
  }

  boolean hasKey() {
    if (apiKey == null) {
      apiKey = "";
      try {
        java.io.File f = keyFile();
        String txt = readTextFile(f);   // 【Android】メインタブの readTextFile を使う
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
    try {
      writeTextFile(keyFile(), k);   // 【Android】メインタブの writeTextFile を使う
    } catch (Exception e) {}
    apiKey = k;
  }

  /** 保存したAPIキーを消す */
  void clearKey() {
    try { keyFile().delete(); } catch (Exception e) {}
    apiKey = "";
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
    new Thread(new Runnable() { public void run() {
      String reply = null, err = null;
      try {
        reply = callGemini(t);
      } catch (Exception e) {
        err = e.getMessage();
      }
      if (gen != generation) return;   // 途中でリセットされたら捨てる
      if (reply != null) addMessage(new AIMessage(false, reply, false));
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
    sysPart.setString("text", AI_SYSTEM_PROMPT);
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
