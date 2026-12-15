
library dev_icons;

import "package:flutter/widgets.dart";

/// Vendored fix: IconData is final on current Flutter SDKs, so the old
/// DevIconData subclass is replaced by plain IconData constants pointing
/// at this package's DevIcons font.
const String kDevIconsFontFamily = "DevIcons";
const String kDevIconsFontPackage = "dev_icons";

IconData devIcon(int codePoint) =>
    IconData(codePoint, fontFamily: kDevIconsFontFamily, fontPackage: kDevIconsFontPackage);
