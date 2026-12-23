import 'package:flutter/material.dart';

import 'package:agc_flutter/l10n/app_localizations.dart';

import '../theme/agc_tokens.dart';

import '../widgets/agc/agc.dart';

import 'doc_webview_screen.dart';



/// 飞控说明书界面 - 展示四款飞控的入口

class FlightControllerManualScreen extends StatelessWidget {

  final VoidCallback? onBack;



  const FlightControllerManualScreen({

    super.key,

    this.onBack,

  });



  @override

  Widget build(BuildContext context) {

    final scheme = Theme.of(context).colorScheme;

    final l10n = AppLocalizations.of(context)!;

    final fcList = _buildFcList(l10n);



    return AgcPageScaffold(

      title: l10n.flightControllerManual,

      embedded: false,  // 整页：true 会渲染成 300px 的实色浮层（浅色即一块纯白）

      onBack: onBack,

      accentColor: AgcPalette.flightControl,

      body: SingleChildScrollView(

        padding: const EdgeInsets.all(AgcSpacing.lg),

        child: Column(

          crossAxisAlignment: CrossAxisAlignment.start,

          children: [

            Text(

              l10n.fcManualSelectHint,

              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 14),

            ),

            const SizedBox(height: AgcSpacing.lg),

            ...fcList.map((fc) => Padding(

                  padding: const EdgeInsets.only(bottom: AgcSpacing.md),

                  child: _buildFlightControllerCard(context, fc, scheme),

                )),

          ],

        ),

      ),

    );

  }



  static List<_FlightControllerInfo> _buildFcList(AppLocalizations l10n) => [

        _FlightControllerInfo(

          name: 'AET-405A-WING',

          description: l10n.fcManual405Description,

          imageAsset: 'assets/images/connection_devices/aet_405a_spp.webp',

          docUrl: 'https://doc.example.com/books/aet-f405agc',

        ),

        _FlightControllerInfo(

          name: 'AET-H743-Basic',

          description: l10n.fcManual743BasicDescription,

          imageAsset: 'assets/images/connection_devices/aet_h743_spp.webp',

          docUrl: 'https://doc.example.com/books/aet-h743basicagc',

        ),

        _FlightControllerInfo(

          name: 'AET-U7',

          description: l10n.fcManualU7Description,

          imageAsset: 'assets/images/connection_devices/aet_u7.webp',

          docUrl: 'https://doc.example.com/books/aet-u7agc',

        ),

        _FlightControllerInfo(

          name: 'AET-H743-Air',

          description: l10n.fcManual743AirDescription,

          imageAsset: 'assets/images/connection_devices/aet_h743_air.webp',

          docUrl: 'https://doc.example.com/books/aet-h743-airagc',

        ),

        _FlightControllerInfo(
          name: 'AET-H743-Air pro',
          description: l10n.fcManual743AirDescription,
          imageAsset: 'assets/images/connection_devices/aet_h743_air.webp',
          docUrl: 'https://doc.example.com/books/aet-h743-airagc',
        ),

      ];



  Widget _buildFlightControllerCard(

    BuildContext context,

    _FlightControllerInfo info,

    ColorScheme scheme,

  ) {

    return Material(

      color: scheme.surfaceContainerLow,

      borderRadius: BorderRadius.circular(AgcRadius.lg),

      clipBehavior: Clip.antiAlias,

      child: InkWell(

        onTap: () => _openDoc(context, info),

        child: Padding(

          padding: const EdgeInsets.all(AgcSpacing.md),

          child: Row(

            children: [

              ClipRRect(

                borderRadius: BorderRadius.circular(AgcRadius.md),

                child: Image.asset(

                  info.imageAsset,

                  width: 72,

                  height: 72,

                  fit: BoxFit.cover,

                  errorBuilder: (_, __, ___) => Container(

                    width: 72,

                    height: 72,

                    color: scheme.surfaceContainerHighest,

                    child: Icon(Icons.memory, color: scheme.primary),

                  ),

                ),

              ),

              const SizedBox(width: AgcSpacing.md),

              Expanded(

                child: Column(

                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [

                    Text(

                      info.name,

                      style: Theme.of(context).textTheme.titleMedium?.copyWith(

                            fontWeight: FontWeight.w600,

                          ),

                    ),

                    const SizedBox(height: 4),

                    Text(

                      info.description,

                      style: TextStyle(

                        color: scheme.onSurfaceVariant,

                        fontSize: 13,

                      ),

                    ),

                  ],

                ),

              ),

              Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),

            ],

          ),

        ),

      ),

    );

  }



  void _openDoc(BuildContext context, _FlightControllerInfo info) {

    Navigator.of(context).push(

      MaterialPageRoute<void>(

        builder: (_) => DocWebViewScreen(

          url: info.docUrl,

          showAppBar: true,

          title: info.name,

        ),

      ),

    );

  }

}



class _FlightControllerInfo {

  const _FlightControllerInfo({

    required this.name,

    required this.description,

    required this.imageAsset,

    required this.docUrl,

  });



  final String name;

  final String description;

  final String imageAsset;

  final String docUrl;

}

