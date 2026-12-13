import 'item_model_icon.dart';
import 'item_model_raster.dart';
import 'package:flutter/material.dart';

class ItemModelPreview extends StatelessWidget {
  const ItemModelPreview({
    super.key,
    required this.modelKey,
    required this.asset,
    this.spec = const {},
  });
  final String modelKey;
  final String asset;
  final Map<String, dynamic> spec;
  @override
  Widget build(BuildContext context) => asset.startsWith(ItemModelRaster.prefix)
      ? ItemModelIcon(source: asset)
      : asset.startsWith('http')
      ? Image.network(asset, fit: BoxFit.contain)
      : Image.asset(asset, fit: BoxFit.contain);
}
