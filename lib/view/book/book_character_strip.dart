import 'package:book/common/app_colors.dart';
import 'package:book/common/pic_widget.dart';
import 'package:book/entity/book_character.dart';
import 'package:flutter/material.dart';

class BookCharacterStrip extends StatelessWidget {
  const BookCharacterStrip({super.key, required this.characters});

  final List<BookCharacter> characters;

  @override
  Widget build(BuildContext context) {
    if (characters.isEmpty) return const SizedBox.shrink();
    final palette = AppPalette.of(context);
    return ColoredBox(
      color: palette.sheet,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Text(
              '角色卡',
              style: TextStyle(
                color: palette.ink,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = (constraints.maxWidth * 0.43).clamp(144.0, 210.0);
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
                child: IntrinsicHeight(
                  child: Row(
                    spacing: 10,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final character in characters)
                        SizedBox(
                          width: width,
                          child: _CharacterCard(
                            character: character,
                            palette: palette,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CharacterCard extends StatelessWidget {
  const _CharacterCard({required this.character, required this.palette});

  final BookCharacter character;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppDimens.cardRadius);
    return Material(
      color: palette.fill,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: () => _showProfile(context),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CharacterHeader(character: character, palette: palette),
              if (character.description.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  character.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showProfile(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: palette.sheet,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.65,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _CharacterHeader(
                  character: character,
                  palette: palette,
                  full: true,
                ),
                if (character.description.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    character.description,
                    style: TextStyle(
                      color: palette.ink,
                      fontSize: 15,
                      height: 1.6,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CharacterHeader extends StatelessWidget {
  const _CharacterHeader({
    required this.character,
    required this.palette,
    this.full = false,
  });

  final BookCharacter character;
  final AppPalette palette;
  final bool full;

  @override
  Widget build(BuildContext context) {
    final size = full ? 56.0 : 40.0;
    return Row(
      spacing: 8,
      children: [
        PicWidget(
          character.avatar,
          width: size,
          height: size,
          radius: size / 2,
          placeholder: ColoredBox(
            color: palette.accentSoft,
            child: Icon(Icons.person, color: palette.accent, size: size * 0.6),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Text(
                character.name,
                maxLines: full ? null : 1,
                overflow: full ? null : TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: full ? 18 : 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (character.role.isNotEmpty)
                Text(
                  character.role,
                  maxLines: full ? null : 1,
                  overflow: full ? null : TextOverflow.ellipsis,
                  style: TextStyle(color: palette.inkSecondary, fontSize: 12),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
