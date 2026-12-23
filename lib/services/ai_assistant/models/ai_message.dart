/// AI 消息模型
/// 用于构建与 AI 服务的对话消息
class AIMessage {
  final String role; // system, user, assistant
  final String content;

  AIMessage({
    required this.role,
    required this.content,
  });

  /// 创建系统消息
  factory AIMessage.system(String content) {
    return AIMessage(role: 'system', content: content);
  }

  /// 创建用户消息
  factory AIMessage.user(String content) {
    return AIMessage(role: 'user', content: content);
  }

  /// 创建助手消息
  factory AIMessage.assistant(String content) {
    return AIMessage(role: 'assistant', content: content);
  }

  /// 转换为 JSON
  Map<String, dynamic> toJson() {
    return {
      'role': role,
      'content': content,
    };
  }

  /// 从 JSON 创建
  factory AIMessage.fromJson(Map<String, dynamic> json) {
    return AIMessage(
      role: json['role'] as String,
      content: json['content'] as String,
    );
  }
}
