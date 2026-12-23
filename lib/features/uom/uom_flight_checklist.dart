class UomChecklistItem {
  const UomChecklistItem({
    required this.id,
    required this.title,
    required this.description,
  });

  final String id;
  final String title;
  final String description;
}

class UomChecklistSection {
  const UomChecklistSection({
    required this.title,
    required this.items,
  });

  final String title;
  final List<UomChecklistItem> items;
}

class UomFlightChecklist {
  static List<UomChecklistSection> template() {
    return const <UomChecklistSection>[
      UomChecklistSection(
        title: 'A. Pre-flight Preparation',
        items: <UomChecklistItem>[
          UomChecklistItem(
            id: 'A1',
            title: 'Confirm UOM Configuration',
            description:
                'appId/appKey/source/uasModel/uscCode/platform are saved and validated.',
          ),
          UomChecklistItem(
            id: 'A2',
            title: 'Confirm Positioning Quality',
            description:
                'GNSS status is stable, position and altitude fields are available, and unknown-value ratio is estimated below 10%.',
          ),
          UomChecklistItem(
            id: 'A3',
            title: 'Confirm Integration Time Window',
            description:
                'Real-flight start/end time is consistent with UOM integration test samples.',
          ),
        ],
      ),
      UomChecklistSection(
        title: 'B. Flight Stage',
        items: <UomChecklistItem>[
          UomChecklistItem(
            id: 'B1',
            title: 'Continuous Reporting Frequency',
            description:
                'When online, the interval between adjacent packets is <= 1s.',
          ),
          UomChecklistItem(
            id: 'B2',
            title: 'Position Range Validation',
            description:
                'Ground station and drone positions fall within the test-case ranges.',
          ),
          UomChecklistItem(
            id: 'B3',
            title: 'Dynamic Value Validation',
            description:
                'Max values of ground speed / relative altitude / vertical speed / geodetic altitude / barometric altitude are within tolerance.',
          ),
          UomChecklistItem(
            id: 'B4',
            title: 'Track Point Count',
            description:
                'Minimum track-point count of a single flight meets integration requirements.',
          ),
        ],
      ),
      UomChecklistSection(
        title: 'C. Offline-to-Online Replay',
        items: <UomChecklistItem>[
          UomChecklistItem(
            id: 'C1',
            title: 'Execute Offline Operation',
            description:
                'At least one flight sortie includes an offline period.',
          ),
          UomChecklistItem(
            id: 'C2',
            title: 'Replay After Reconnect',
            description:
                'Data generated during offline periods is replayed in flight-time order while preserving original timestamps.',
          ),
          UomChecklistItem(
            id: 'C3',
            title: 'Realtime Recovery After Replay',
            description:
                'Replay and realtime reporting run in parallel without blocking subsequent 1Hz uploads.',
          ),
        ],
      ),
      UomChecklistSection(
        title: 'D. Test Wrap-up',
        items: <UomChecklistItem>[
          UomChecklistItem(
            id: 'D1',
            title: 'Export Integration Reports',
            description:
                'Export local JSON and Markdown reports, and ensure archive paths are traceable.',
          ),
          UomChecklistItem(
            id: 'D2',
            title: 'Check Failure Samples',
            description:
                'Inspect recent error codes, failure causes, and packet hex samples, then fix issues.',
          ),
          UomChecklistItem(
            id: 'D3',
            title: 'Confirm Pass Result',
            description:
                'Enter formal reporting only after all UOM-side verification items pass.',
          ),
        ],
      ),
    ];
  }

  static String toMarkdown() {
    final sections = template();
    final b = StringBuffer();
    b.writeln('# UOM Real-flight Scripted Verification Checklist');
    b.writeln();
    b.writeln(
      '> Note: Check each item in order for every sortie. It is recommended to record issues in "Notes" and archive them with the integration report.',
    );
    b.writeln();
    for (final section in sections) {
      b.writeln('## ${section.title}');
      b.writeln();
      for (final item in section.items) {
        b.writeln('- [ ] ${item.id} ${item.title}');
        b.writeln('  - ${item.description}');
      }
      b.writeln();
    }
    return b.toString();
  }
}
