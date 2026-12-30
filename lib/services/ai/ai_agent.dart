/// 使用者常用的 AI。App 依選擇換規則的寫法與「提供給 AI」的送出方式。
enum AiAgent {
  /// 預設：規則照 Markdown 連結寫，可分享文字或檔案到指定的專案對話
  claude('claude'),

  /// 連結可以直接點；分享時不能選對話，所以以複製、下載檔案為主
  chatgpt('chatgpt'),

  /// 連結會被包成搜尋，網址要放程式碼區塊、複製後分享到蕉遊；分享時也不能選對話
  gemini('gemini'),

  /// 自架的 Open WebUI：操作同 ChatGPT，但知識庫有 Syncthing 同步過去的筆記，
  /// 對話裡沒有的先查知識庫
  openWebUi('open_webui');

  final String storageValue;

  /// 畫面上的名稱
  String get label => switch (this) {
    AiAgent.claude => 'Claude',
    AiAgent.chatgpt => 'ChatGPT',
    AiAgent.gemini => 'Gemini',
    AiAgent.openWebUi => 'Open WebUI',
  };

  const AiAgent(this.storageValue);

  static AiAgent fromStorage(String? value) => AiAgent.values.firstWhere(
    (a) => a.storageValue == value,
    orElse: () => AiAgent.claude,
  );

  /// 分享（文字或檔案）時能不能指定要放進哪個對話
  bool get canShareToConversation => this == AiAgent.claude;

  /// 知識庫裡有沒有旅途筆記；有的話規則要說明對話與知識庫以哪個為準
  bool get hasKnowledgeBase => this == AiAgent.openWebUi;
}
