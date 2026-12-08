import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class ProofPhoto {
  const ProofPhoto(this.bytes);

  final Uint8List bytes;
}

Future<ImageSource?> chooseImageSource(BuildContext context) {
  return showModalBottomSheet<ImageSource>(
    context: context,
    showDragHandle: true,
    builder: (context) {
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      );
    },
  );
}

class PhotoUploader extends StatefulWidget {
  const PhotoUploader({
    super.key,
    required this.photos,
    required this.onChanged,
    this.maxPhotos = 3,
    this.enabled = true,
    this.label = 'Delivery photos',
    this.emptyHint = 'Add up to 3 photos.',
  });

  final List<ProofPhoto> photos;
  final ValueChanged<List<ProofPhoto>> onChanged;
  final int maxPhotos;
  final bool enabled;
  final String label;
  final String emptyHint;

  @override
  State<PhotoUploader> createState() => _PhotoUploaderState();
}

class _PhotoUploaderState extends State<PhotoUploader> {
  bool _picking = false;

  Future<void> _add() async {
    if (!widget.enabled ||
        _picking ||
        widget.photos.length >= widget.maxPhotos) {
      return;
    }

    final source = await chooseImageSource(context);
    if (source == null || !mounted) {
      return;
    }

    setState(() => _picking = true);
    try {
      final picker = ImagePicker();
      final next = [...widget.photos];
      if (source == ImageSource.gallery) {
        final files =
            await picker.pickMultiImage(imageQuality: 60, maxWidth: 1280);
        final room = widget.maxPhotos - next.length;
        for (final file in files.take(room)) {
          next.add(ProofPhoto(await file.readAsBytes()));
        }
      } else {
        final file = await picker.pickImage(
          source: ImageSource.camera,
          imageQuality: 60,
          maxWidth: 1280,
        );
        if (file != null) {
          next.add(ProofPhoto(await file.readAsBytes()));
        }
      }
      if (!mounted) {
        return;
      }
      if (next.length != widget.photos.length) {
        widget.onChanged(next);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Could not read that photo. Try another one.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _picking = false);
      }
    }
  }

  void _remove(int index) {
    final next = [...widget.photos]..removeAt(index);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
                child: Text(widget.label,
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600))),
            Text(
              '${widget.photos.length} / ${widget.maxPhotos} uploaded',
              style: const TextStyle(fontSize: 10, color: Color(0xFF777777)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.15,
          children: [
            for (var index = 0; index < widget.maxPhotos; index++)
              _PhotoSlot(
                photo:
                    index < widget.photos.length ? widget.photos[index] : null,
                label: index == 0 ? 'Photo 1' : 'Photo ${index + 1}',
                busy: _picking,
                onTap: !widget.enabled
                    ? null
                    : () {
                        if (index < widget.photos.length) {
                          _remove(index);
                        } else {
                          _add();
                        }
                      },
              ),
          ],
        ),
        if (widget.photos.isEmpty) ...[
          const SizedBox(height: 6),
          Text(widget.emptyHint,
              style: const TextStyle(fontSize: 11, color: Color(0xFF777777))),
        ],
      ],
    );
  }
}

class _PhotoSlot extends StatelessWidget {
  const _PhotoSlot(
      {required this.photo,
      required this.label,
      required this.busy,
      required this.onTap});

  final ProofPhoto? photo;
  final String label;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFFAFAFA),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: Color(0xFFE5E7EB)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: busy ? null : onTap,
        child: photo == null
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                      label.endsWith('1')
                          ? Icons.photo_camera_outlined
                          : Icons.add,
                      color: const Color(0xFFE41B23),
                      size: 18),
                  const SizedBox(height: 2),
                  Text(label,
                      style: const TextStyle(
                          fontSize: 10, color: Color(0xFF777777))),
                ],
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(photo!.bytes, fit: BoxFit.cover),
                  ),
                  const Positioned(
                    right: 4,
                    bottom: 4,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                          color: Color(0x99000000),
                          borderRadius: BorderRadius.all(Radius.circular(4))),
                      child: Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                        child: Text('Saved',
                            style: TextStyle(color: Colors.white, fontSize: 8)),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
