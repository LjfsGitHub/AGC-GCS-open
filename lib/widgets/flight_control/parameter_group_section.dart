import 'package:flutter/material.dart';

class ParameterGroupSection extends StatelessWidget {
  const ParameterGroupSection({
    super.key,
    required this.title,
    required this.child,
    this.dirtyCount = 0,
    this.initiallyExpanded = true,
  });

  final String title;
  final Widget child;
  final int dirtyCount;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        title: Text(title),
        trailing: dirtyCount > 0
            ? Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text('$dirtyCount'),
              )
            : null,
        children: [Padding(padding: const EdgeInsets.all(12), child: child)],
      ),
    );
  }
}
