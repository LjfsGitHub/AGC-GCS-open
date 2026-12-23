import 'package:flutter/material.dart';

import '../../widgets/dtu/dtu_device_info_panel.dart';

/// 实时定位 Tab（紧凑，可滚动）。
class DtuLiveMapTab extends StatelessWidget {
  const DtuLiveMapTab({super.key});

  @override
  Widget build(BuildContext context) {
    return const SingleChildScrollView(
      padding: EdgeInsets.only(bottom: 2),
      child: DtuDeviceInfoPanel(compact: true),
    );
  }
}
