/// 离线语音包（神经 TTS 模型）的描述与下载源。
///
/// 设计：引擎（sherpa-onnx 原生库）随安装包走，模型按需下载，
/// 避免安装包膨胀 100MB+。模型放在自有服务器上，GitHub 仅作测试源。
library;

class TtsModelSpec {
  const TtsModelSpec({
    required this.id,
    required this.displayName,
    required this.fileName,
    required this.sizeBytes,
    required this.url,
    required this.mirrorUrl,
    required this.modelFile,
    required this.tokensFile,
    required this.lexiconFile,
  });

  /// 目录名与内部标识。
  final String id;

  /// 设置页展示名。
  final String displayName;

  /// 下载文件名（.zip 或 .tar.bz2）。
  final String fileName;

  /// 压缩包大小，用于下载前提示。
  final int sizeBytes;

  /// 主下载源（自有服务器）。
  final String url;

  /// 备用源（GitHub / 镜像），主源失败时尝试，可为空。
  final String mirrorUrl;

  /// 解压后必须存在的文件（相对模型目录）。
  final String modelFile;
  final String tokensFile;
  final String lexiconFile;

  String get sizeLabel => '${(sizeBytes / 1048576).toStringAsFixed(0)} MB';
}

/// 中文女声（VITS，端到端，自带声码器）。
///
/// 备选：`matcha-icefall-zh-baker`（72MB + 30MB vocoder，自然度更好）
///       `vits-zh-aishell3`（140MB，多说话人）。
/// 选 fanchen-C 是因为端到端单文件、部署最简单。
const TtsModelSpec kVitsZhFanchenC = TtsModelSpec(
  id: 'vits-zh-fanchen-C',
  displayName: '中文女声（离线）',
  fileName: 'vits-zh-fanchen-C.zip',
  sizeBytes: 117761559, // 112.3 MB（zip，解压后 131MB）
  // 下载地址为占位符，部署时替换为自有下载中心地址。
  url: 'https://download.example.com/AGC/TTS/vits-zh-fanchen-C.zip',
  mirrorUrl: '',
  modelFile: 'vits-zh-hf-fanchen-C.onnx',
  tokensFile: 'tokens.txt',
  lexiconFile: 'lexicon.txt',
);

/// 当前提供的离线语音包（后续可加英文、男声）。
const List<TtsModelSpec> kTtsModels = <TtsModelSpec>[kVitsZhFanchenC];
