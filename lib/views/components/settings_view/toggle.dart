import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../../util/app_design.dart';

class Toggle extends StatelessWidget {
  final String label;
  final String? description;
  final bool toggle;
  final ValueChanged<bool> setFunc;

  const Toggle({
    super.key,
    required this.label,
    this.description,
    required this.toggle,
    required this.setFunc,
  });

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _changeValue(!toggle),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: AppTypography.cardTitle),
                    if (description != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        description!,
                        style: AppTypography.caption.copyWith(height: 1.35),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              CupertinoSwitch(
                value: toggle,
                onChanged: _changeValue,
                activeTrackColor: AppColors.accent,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _changeValue(bool value) {
    HapticFeedback.selectionClick();
    setFunc(value);
  }
}
