import 'package:agc_flutter/widgets/flight_control/fc_settings_panel_slot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('保留已访问面板状态并传递激活状态', (tester) async {
    var isActive = true;
    late StateSetter updateHost;
    _PanelProbeState.initCount = 0;
    _PanelProbeState.disposeCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            updateHost = setState;
            return FcSettingsPanelSlot(
              isActive: isActive,
              builder: (_, active) => _PanelProbe(isActive: active),
            );
          },
        ),
      ),
    );

    expect(_PanelProbeState.initCount, 1);
    expect(find.text('active'), findsOneWidget);

    updateHost(() => isActive = false);
    await tester.pump();
    expect(_PanelProbeState.initCount, 1);
    expect(_PanelProbeState.disposeCount, 0);
    expect(find.text('inactive', skipOffstage: false), findsOneWidget);

    updateHost(() => isActive = true);
    await tester.pump();
    expect(_PanelProbeState.initCount, 1);
    expect(find.text('active'), findsOneWidget);
  });
}

class _PanelProbe extends StatefulWidget {
  const _PanelProbe({required this.isActive});

  final bool isActive;

  @override
  State<_PanelProbe> createState() => _PanelProbeState();
}

class _PanelProbeState extends State<_PanelProbe> {
  static int initCount = 0;
  static int disposeCount = 0;

  @override
  void initState() {
    super.initState();
    initCount++;
  }

  @override
  void dispose() {
    disposeCount++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(widget.isActive ? 'active' : 'inactive');
  }
}
