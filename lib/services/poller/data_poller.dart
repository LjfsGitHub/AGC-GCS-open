/// 数据轮询器接口
/// 所有连接类型的数据轮询器都应实现此接口
abstract class DataPoller {
  /// 断开连接
  void disconnect();

  /// 停止线程/任务
  void stopThread();

  /// 写入数据
  void writeData(List<int> data);

  /// 启动线程/任务
  void startThread();
}
