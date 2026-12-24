import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Licence notices for third-party code that isn't a pub dependency, so
/// Flutter's own build-time license collection (what backs
/// `showLicensePage()`) never sees it. Includes vendored MapLibre and
/// Three.js code bundled with the map and airport plugins.
///
/// Call [registerThirdPartyLicenses] once, before `runApp`.
void registerThirdPartyLicenses() {
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks([
      'maplibre-gl-js',
    ], _mapLibreLicense);
    yield LicenseEntryWithLineBreaks(
      ['three.js 0.160.1'],
      await rootBundle.loadString(
        'assets/airline_tycoon/scene/vendor/THREE-LICENSE.txt',
      ),
    );
    yield LicenseEntryWithLineBreaks(
      ['Stockfish.js 19.0.2'],
      'Stockfish.js (c) 2026, Chess.com, LLC. Based on Stockfish (c) '
      'T. Romstad, M. Costalba, J. Kiiski, G. Linscott and other '
      'contributors.\n\n'
      'The Chess Analysis plugin runs this engine unmodified, as a separate '
      'program. Its source code is at '
      'https://github.com/nmrugg/stockfish.js/tree/v19.0.2\n\n'
      '${await rootBundle.loadString('assets/chess_analysis/engine/STOCKFISH-LICENSE.txt')}',
    );
  });
}

const _mapLibreLicense = '''
MapLibre GL JS

Copyright (c) 2019, MapLibre contributors
Copyright (c) 2016, Mapbox
All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice,
   this list of conditions and the following disclaimer.
2. Redistributions in binary form must reproduce the above copyright
   notice, this list of conditions and the following disclaimer in the
   documentation and/or other materials provided with the distribution.
3. Neither the name of the copyright holder nor the names of its
   contributors may be used to endorse or promote products derived from
   this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
POSSIBILITY OF SUCH DAMAGE.
''';
