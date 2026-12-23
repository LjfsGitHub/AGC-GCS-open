/// 飞控参数缓存「全量就绪」判定（纯函数，便于单测）。
///
/// USB / TCP / UDP 等链路在连接时已完成全量拉参，但飞控设置子页切换时
/// State 会重建并再次请求参数。若此时退化成全量 `PARAM_REQUEST_LIST`，
/// provider 会清空整份参数缓存重新下载，导致所有子页反复弹出「正在刷新参数」
/// 整页遮罩（USB 防抖仅 2 秒，切页几乎必然放行）。
///
/// 只有缓存数量接近飞控声明的 `param_count` 才算完整；声明值缺失或异常时
/// 退化为保守的固定下限，避免把「只收到少量参数」误判为加载完成。
const int kFcParamCacheMinCount = 200;
const int kFcParamCacheMinDeclaredCount = 30;
const int kFcParamCacheMaxDeclaredCount = 5000;
const double kFcParamCacheCompletenessRatio = 0.98;

bool fcParamCacheIsComplete({
  required int cachedCount,
  required int declaredCount,
  int minCachedCount = kFcParamCacheMinCount,
  int minDeclaredCount = kFcParamCacheMinDeclaredCount,
  int maxDeclaredCount = kFcParamCacheMaxDeclaredCount,
  double completenessRatio = kFcParamCacheCompletenessRatio,
}) {
  if (cachedCount <= 0) return false;
  if (declaredCount >= minDeclaredCount &&
      declaredCount <= maxDeclaredCount) {
    final required = (declaredCount * completenessRatio).ceil();
    return cachedCount >= required;
  }
  return cachedCount >= minCachedCount;
}
