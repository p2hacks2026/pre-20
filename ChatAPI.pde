/**
 * ============================================================
 *  ChatAPI.pde ― グループチャット（メンバー全員で 1 つの部屋）の「機能」だけのタブ
 * ============================================================
 *  ・見た目（描画）は一切含みません。画面は ChatScreen で自由に作ってください。
 *  ・ログインすると自動で動き出し（chat.start()）、ログアウトで止まります。
 *  ・通信は裏側（別スレッド）で行うので、draw() の中から呼んでも画面は止まりません。
 *  ・事前に Supabase で group_chat.sql を 1 回実行しておく必要があります。
 *  ・使い方の一覧は CHAT_API.md を見てください。
 *  ・【Android】時刻の読み取りと入力ウィンドウを Android 用に変えています（ほかは PC 版と同じ）
 *
 *  よく使うもの:
 *    chat.enterRoom() / chat.leaveRoom()   部屋に入る / 出る（入っている間は自動で既読）
 *    chat.getMessages()        メッセージ一覧（古い → 新しい）
 *    chat.nameOf(msg)          送った人の名前
 *    chat.send("こんにちは")    送信
 *    chat.sendWithDialog()     入力ウィンドウを出して送信（日本語入力が確実）
 *    chat.totalUnread()        未読の数
 *    chat.readCount(msg)       そのメッセージを読んだ人の数（自分と送り主を除く）
 *    chat.getMembers()         メンバー一覧（自分も含む）
 *    chat.toggleReaction(msg)  相手のメッセージに「！」を付ける／取り消す（chat_reactions.sql が必要）
 *    chat.reactionCount(msg)   そのメッセージに付いた「！」の数
 *    chat.reactedByMe(msg)     自分が「！」を付けているか
 * ============================================================
 */

ChatService chat = new ChatService();

// ---------- メンバー ----------
class ChatMember {
  String id;        // なかまSNSのユーザーID
  String name;      // 表示名
  color col;        // アイコンの色（なかまSNSのプロフィールで選んだ色）
  boolean isMe;     // 自分なら true
  ChatMember(String id, String name, color col, boolean isMe) { this.id = id; this.name = name; this.col = col; this.isMe = isMe; }
  String initial() { return name.length() > 0 ? new String(Character.toChars(name.codePointAt(0))) : "?"; }
}

// ---------- メッセージ ----------
class ChatMessage {
  long id;            // 番号（新しいほど大きい）
  String senderId;    // 送った人のID（名前は chat.nameOf(msg)）
  String body;        // 本文
  String createdAt;   // 送信時刻（ISO形式）
  boolean mine;       // 自分が送ったものなら true
  String time = "";   // 表示用の時刻 "15:42"
  String date = "";   // 表示用の日付 "2026年12月6日"
  String dateKey = "";// 日付が変わったか判定する用 "2026-12-06"
  float anim = 0;     // 演出用の自由な変数（新着は 0、最初から読み込んだ分は 1）

  ChatMessage(JSONObject o, String me) {
    id = o.getLong("id");
    senderId = o.getString("sender_id");
    body = o.getString("body");
    createdAt = o.getString("created_at");
    mine = senderId.equals(me);
    // 【Android】java.time の代わりに Calendar で、スマホの時刻の設定に合わせて表示する
    try {
      long t = isoToMillis(createdAt);
      if (t > 0) {
        java.util.Calendar z = java.util.Calendar.getInstance();
        z.setTimeInMillis(t);
        int y = z.get(java.util.Calendar.YEAR), mo = z.get(java.util.Calendar.MONTH) + 1, d = z.get(java.util.Calendar.DAY_OF_MONTH);
        time = nf(z.get(java.util.Calendar.HOUR_OF_DAY), 2) + ":" + nf(z.get(java.util.Calendar.MINUTE), 2);
        date = y + "年" + mo + "月" + d + "日";
        dateKey = y + "-" + nf(mo, 2) + "-" + nf(d, 2);
      }
    } catch (Exception e) {}
  }
}

// ---------- 本体 ----------
class ChatService {
  int pollInterval = 2500;   // 新着の確認間隔（ミリ秒）
  int keep = 200;            // 手元に置いておくメッセージの最大数

  // ---- 状態（読むだけにしてください） ----
  volatile boolean loading = false;   // 最初の読み込み中
  volatile boolean sending = false;   // 送信中
  volatile String lastError = "";     // 最後に起きたエラー（日本語）
  volatile int version = 0;           // メッセージが増えるたびに +1（スクロールの合図などに）
  volatile String notice = "";        // 部屋の外にいるときの「〇〇: 本文」のお知らせ
  volatile int noticeAt = -100000;    // お知らせが出た時刻（millis()）

  private final Object lock = new Object();
  private ArrayList<ChatMember> members = new ArrayList<ChatMember>();
  private ArrayList<ChatMessage> messages = new ArrayList<ChatMessage>();
  private HashMap<String, Long> reads = new HashMap<String, Long>();   // user_id → どこまで読んだか
  private HashMap<Long, java.util.HashSet<String>> reactions = new HashMap<Long, java.util.HashSet<String>>();   // メッセージ番号 → 「！」を付けた人
  private java.util.HashSet<Long> reactPending = new java.util.HashSet<Long>();   // 送信中のリアクション（読み込みで上書きしない）
  volatile String reactError = "";    // リアクションのエラー（日本語）
  volatile int reactErrorAt = -100000;
  private volatile boolean running = false;
  private volatile boolean inRoom = false;
  private volatile long myLastRead = 0;
  private java.util.concurrent.ConcurrentLinkedQueue<String> queue = new java.util.concurrent.ConcurrentLinkedQueue<String>();
  private final String COLS = "id,sender_id,body,created_at";

  // ================= 使う側の関数 =================

  /** ログイン後に呼ぶ（BangApp では自動） */
  void start() {
    if (running) return;
    running = true;
    loading = true;
    new Thread(new Runnable() { public void run() { firstLoad(); pollLoop(); } }).start();
  }

  /** ログアウト時に呼ぶ（自動） */
  void stop() {
    running = false;
    inRoom = false;
    myLastRead = 0;
    synchronized (lock) {
      members = new ArrayList<ChatMember>();
      messages = new ArrayList<ChatMessage>();
      reads = new HashMap<String, Long>();
      reactions = new HashMap<Long, java.util.HashSet<String>>();
      reactPending.clear();
    }
    queue.clear();
  }

  /** 部屋に入る（チャット画面を開いたときに呼ぶ）。入っている間は自動で既読になる */
  void enterRoom() {
    inRoom = true;
    notice = "";
    runAsync(new Runnable() { public void run() { markReadToLatest(); } });
  }

  /** 部屋から出る（チャット画面を閉じたときに呼ぶ） */
  void leaveRoom() { inRoom = false; }

  boolean isInRoom() { return inRoom; }

  /** メッセージ一覧（古い → 新しい）。コピーを返すので draw() で毎回呼んでOK */
  ArrayList<ChatMessage> getMessages() {
    synchronized (lock) { return new ArrayList<ChatMessage>(messages); }
  }

  /** メンバー一覧（自分も含む） */
  ArrayList<ChatMember> getMembers() {
    synchronized (lock) { return new ArrayList<ChatMember>(members); }
  }

  /** ID からメンバーを探す（見つからなければ null） */
  ChatMember findMember(String id) {
    synchronized (lock) {
      for (ChatMember m : members) if (m.id.equals(id)) return m;
    }
    return null;
  }

  /** メッセージを送った人（見つからなければ null） */
  ChatMember senderOf(ChatMessage msg) { return findMember(msg.senderId); }

  /** メッセージを送った人の名前 */
  String nameOf(ChatMessage msg) {
    if (msg.mine) return myName;
    ChatMember m = findMember(msg.senderId);
    return m != null ? m.name : "（退会したメンバー）";
  }

  /** 部屋にメッセージを送る（空文字は無視） */
  void send(String text) {
    if (text == null) return;
    String t = text.trim();
    if (t.length() == 0) return;
    if (t.length() > 2000) t = t.substring(0, 2000);
    queue.add(t);
    if (!sending) runAsync(new Runnable() { public void run() { sendWorker(); } });
  }

  /** 入力ウィンドウを出して送る（日本語入力が確実）。initial は最初に入れておく文字 */
  void sendWithDialog(final String initial) {
    runAsync(new Runnable() {
      public void run() {
        String t = askText("みんなへメッセージ", initial);
        if (t != null) send(t);
      }
    });
  }
  void sendWithDialog() { sendWithDialog(""); }

  /** 未読の数（自分以外が送った、まだ読んでいないメッセージ） */
  int totalUnread() {
    synchronized (lock) {
      int n = 0;
      for (ChatMessage m : messages) if (!m.mine && m.id > myLastRead) n++;
      return n;
    }
  }

  /** そのメッセージを読んだ人の数（自分と送り主は数えない） */
  int readCount(ChatMessage msg) {
    synchronized (lock) {
      int n = 0;
      for (String uid : reads.keySet()) {
        if (uid.equals(myId) || uid.equals(msg.senderId)) continue;
        if (reads.get(uid) >= msg.id) n++;
      }
      return n;
    }
  }

  // ================= 「！」リアクション =================

  /** そのメッセージに付いた「！」の数 */
  int reactionCount(ChatMessage msg) {
    synchronized (lock) {
      java.util.HashSet<String> s = reactions.get(msg.id);
      return s == null ? 0 : s.size();
    }
  }

  /** 自分が「！」を付けているか */
  boolean reactedByMe(ChatMessage msg) {
    synchronized (lock) {
      java.util.HashSet<String> s = reactions.get(msg.id);
      return s != null && myId != null && s.contains(myId);
    }
  }

  /** 相手のメッセージに「！」を付ける（付いていれば取り消す）。画面にはすぐ反映し、裏で保存する */
  void toggleReaction(final ChatMessage msg) {
    if (msg.mine || myId == null) return;
    final boolean add;
    synchronized (lock) {
      if (reactPending.contains(msg.id)) return;   // 連打しても 1 回ずつ
      java.util.HashSet<String> s = reactions.get(msg.id);
      if (s == null) { s = new java.util.HashSet<String>(); reactions.put(msg.id, s); }
      add = !s.contains(myId);
      if (add) s.add(myId); else s.remove(myId);
      reactPending.add(msg.id);
    }
    runAsync(new Runnable() { public void run() {
      ApiResult r;
      if (add) {
        JSONObject o = new JSONObject();
        o.setLong("message_id", msg.id);
        o.setString("user_id", myId);
        r = request("POST", "/rest/v1/chat_reactions", o.toString(), "return=minimal");
      } else {
        r = request("DELETE", "/rest/v1/chat_reactions?message_id=eq." + msg.id + "&user_id=eq." + myId, null, null);
      }
      synchronized (lock) {
        reactPending.remove(msg.id);
        if (!r.ok()) {   // 失敗したら元に戻す
          java.util.HashSet<String> s = reactions.get(msg.id);
          if (s != null) { if (add) s.remove(myId); else s.add(myId); }
        }
      }
      if (!r.ok()) {
        reactError = "「！」を付けられませんでした（chat_reactions.sql を実行したか確認してください）";
        reactErrorAt = millis();
      }
    }});
  }

  // 手元にあるメッセージのリアクションをまとめて読み込む
  private void loadReactions() {
    long oldest;
    synchronized (lock) {
      if (messages.isEmpty()) return;
      oldest = messages.get(0).id;
    }
    ApiResult r = request("GET", "/rest/v1/chat_reactions?select=message_id,user_id&message_id=gte." + oldest, null, null);
    if (!r.ok()) return;
    JSONArray a = parseJSONArray(r.body);
    HashMap<Long, java.util.HashSet<String>> map = new HashMap<Long, java.util.HashSet<String>>();
    for (int i = 0; i < a.size(); i++) {
      JSONObject o = a.getJSONObject(i);
      long id = o.getLong("message_id");
      java.util.HashSet<String> s = map.get(id);
      if (s == null) { s = new java.util.HashSet<String>(); map.put(id, s); }
      s.add(o.getString("user_id"));
    }
    synchronized (lock) {
      for (Long id : reactPending) {   // 送信中のものは、手元の状態を残す
        java.util.HashSet<String> mine = reactions.get(id);
        if (mine != null) map.put(id, mine); else map.remove(id);
      }
      reactions = map;
    }
  }

  /** メンバーの人数（自分も含む） */
  int memberCount() {
    synchronized (lock) { return members.size(); }
  }

  /** お知らせが出てから ms ミリ秒以内なら true */
  boolean hasNotice(int ms) {
    return notice.length() > 0 && millis() - noticeAt < ms;
  }

  // ================= ここから下は内部の処理 =================

  private void runAsync(Runnable r) { new Thread(r).start(); }

  private void fail(String what, ApiResult r) {
    lastError = what + "（" + apiError(r) + "）";
  }

  private void firstLoad() {
    loadMembersNow();
    loadReads();
    ApiResult r = request("GET", "/rest/v1/group_messages?select=" + COLS + "&order=id.desc&limit=100", null, null);
    if (!r.ok()) {
      fail("チャットを読み込めませんでした。group_chat.sql を実行したか確認してください", r);
      loading = false;
      return;
    }
    JSONArray a = parseJSONArray(r.body);
    ArrayList<ChatMessage> list = new ArrayList<ChatMessage>();
    for (int i = a.size() - 1; i >= 0; i--) {
      ChatMessage msg = new ChatMessage(a.getJSONObject(i), myId);
      msg.anim = 1;
      list.add(msg);
    }
    synchronized (lock) { messages = list; }
    loading = false;
    version++;
    loadReactions();
    if (inRoom) markReadToLatest();
  }

  private void loadMembersNow() {
    ApiResult r = request("GET", "/rest/v1/profiles?select=id,display_name,color&is_member=eq.true&order=created_at.asc", null, null);
    if (!r.ok()) { fail("メンバーを読み込めませんでした", r); return; }
    JSONArray a = parseJSONArray(r.body);
    ArrayList<ChatMember> list = new ArrayList<ChatMember>();
    for (int i = 0; i < a.size(); i++) {
      JSONObject o = a.getJSONObject(i);
      String id = o.getString("id");
      list.add(new ChatMember(id, o.getString("display_name"), hexColor(o.getString("color")), id.equals(myId)));
    }
    synchronized (lock) { members = list; }
  }

  private void loadReads() {
    ApiResult r = request("GET", "/rest/v1/chat_reads?select=user_id,last_read_id", null, null);
    if (!r.ok()) return;
    JSONArray a = parseJSONArray(r.body);
    HashMap<String, Long> map = new HashMap<String, Long>();
    for (int i = 0; i < a.size(); i++) {
      JSONObject o = a.getJSONObject(i);
      map.put(o.getString("user_id"), o.getLong("last_read_id"));
    }
    synchronized (lock) { reads = map; }
    Long mine = map.get(myId);
    if (mine != null && mine > myLastRead) myLastRead = mine;
  }

  private long latestId() {
    synchronized (lock) {
      long mx = 0;
      for (ChatMessage m : messages) mx = Math.max(mx, m.id);
      return mx;
    }
  }

  private void markReadToLatest() {
    long last = latestId();
    if (last <= myLastRead) return;
    JSONObject o = new JSONObject();
    o.setLong("p_id", last);
    ApiResult r = request("POST", "/rest/v1/rpc/mark_group_read", o.toString(), null);
    if (r.ok()) {
      myLastRead = last;
      synchronized (lock) { reads.put(myId, last); }
    }
  }

  private void sendWorker() {
    if (sending) return;
    sending = true;
    String text;
    while ((text = queue.poll()) != null) {
      JSONObject o = new JSONObject();
      o.setString("sender_id", myId);
      o.setString("body", text);
      ApiResult r = request("POST", "/rest/v1/group_messages?select=" + COLS, o.toString(), "return=representation");
      if (!r.ok()) { fail("送信できませんでした", r); continue; }
      try {
        JSONArray a = parseJSONArray(r.body);
        if (a != null && a.size() > 0) addMessages(a, false);
      } catch (Exception e) {}
    }
    sending = false;
    if (inRoom) markReadToLatest();
  }

  // 受け取ったメッセージを足す。お知らせを出すかも判定
  private void addMessages(JSONArray a, boolean announce) {
    ChatMessage lastOther = null;
    synchronized (lock) {
      for (int i = 0; i < a.size(); i++) {
        ChatMessage msg = new ChatMessage(a.getJSONObject(i), myId);
        boolean dup = false;
        for (ChatMessage x : messages) if (x.id == msg.id) { dup = true; break; }
        if (dup) continue;
        messages.add(msg);
        if (!msg.mine) lastOther = msg;
        version++;
      }
      while (messages.size() > keep) messages.remove(0);
    }
    if (announce && lastOther != null && !inRoom) {
      String b = lastOther.body.replace("\n", " ");
      if (b.length() > 24) b = b.substring(0, 24) + "…";
      notice = nameOf(lastOther) + ": " + b;
      noticeAt = millis();
    }
  }

  private void pollLoop() {
    long lastMembers = System.currentTimeMillis();
    while (running) {
      try {
        if (myId != null && !loading) {
          ApiResult r = request("GET", "/rest/v1/group_messages?select=" + COLS + "&id=gt." + latestId() + "&order=id.asc&limit=200", null, null);
          if (r.ok()) {
            JSONArray a = parseJSONArray(r.body);
            if (a.size() > 0) addMessages(a, true);
          }
          loadReads();
          loadReactions();
          if (inRoom) markReadToLatest();
          if (System.currentTimeMillis() - lastMembers > 60000) { loadMembersNow(); lastMembers = System.currentTimeMillis(); }
        }
        Thread.sleep(pollInterval);
      } catch (Exception e) {
        try { Thread.sleep(3000); } catch (Exception e2) {}
      }
    }
  }
}

// ---------- 小さな道具（どの画面からでも使えます） ----------

/** "#ff7a59" のような文字を Processing の色にする */
color hexColor(String hex) {
  try {
    if (hex != null && hex.length() == 7 && hex.charAt(0) == '#') return unhex("FF" + hex.substring(1));
  } catch (Exception e) {}
  return #888888;
}

/** 入力ウィンドウを出して文字を受け取る（キャンセルなら null）。日本語入力が確実。
 *  画面が止まらないよう、draw() からではなく別スレッドから呼んでください（chat.sendWithDialog はそうしています）
 *  【Android】Swing の代わりに Android の入力ウィンドウ（メインタブの askInput）を使う */
String askText(String title, String initial) {
  String t = askInput(title, "", initial, ASK_MULTI);
  if (t == null) return null;
  t = t.trim();
  return t.length() == 0 ? null : t;
}

/** 日本語は単語の区切りがないので、1 文字ずつ測って折り返す（先に textFont を設定しておく） */
ArrayList<String> wrapLines(String s, float maxW) {
  ArrayList<String> out = new ArrayList<String>();
  for (String p : s.split("\n", -1)) {
    StringBuilder line = new StringBuilder();
    int i = 0;
    while (i < p.length()) {
      int cp = p.codePointAt(i);
      String ch = new String(Character.toChars(cp));
      if (line.length() > 0 && textWidth(line.toString() + ch) > maxW) {
        out.add(line.toString());
        line = new StringBuilder();
      }
      line.append(ch);
      i += Character.charCount(cp);
    }
    out.add(line.toString());
  }
  return out;
}
