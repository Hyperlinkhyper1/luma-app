import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/cosmetics.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/emotes.dart';

/// An emote written down as `bone.axis` to its keys, each `second:value`.
///
/// Arms and legs hang down at 0. `rx` -90 holds one out to the front, `rz`
/// lifts it sideways (left up is positive, right up negative) and `ry` then
/// swings it inwards or out. There are no elbows or knees.
Emote _move(
  String id,
  List<String> names,
  double length,
  Map<String, String> keys, {
  bool loops = false,
}) {
  final bones = <EmoteBone, Map<MotionAxis, EmoteTrack>>{};
  for (final MapEntry(key: where, value: line) in keys.entries) {
    final [bone, axis] = where.split('.');
    final points = [
      for (final key in line.split(' ')) key.split(':').map(double.parse),
    ];
    final track = EmoteTrack(
      [for (final p in points) p.first],
      [for (final p in points) p.last],
    );
    for (var i = 1; i < track.times.length; i++) {
      if (track.times[i] <= track.times[i - 1]) {
        throw StateError('$id $where: keys out of order');
      }
    }
    if (track.times.first != 0 || (track.times.last - length).abs() > 1e-9) {
      throw StateError('$id $where: has to run from 0 to $length');
    }
    if (loops && (track.values.first - track.values.last) % 360 != 0) {
      throw StateError('$id $where: does not join up');
    }
    (bones[EmoteBone.values.byName(bone)] ??= {})[MotionAxis.values.byName(
          axis,
        )] =
        track;
  }
  return Emote(
    id: id,
    names: Map.fromIterables(const ['en', 'nl', 'fr', 'es', 'zh'], names),
    length: length,
    loops: loops,
    bones: bones,
  );
}

final moves = [
  _move(
    'wave',
    ['Wave', 'Zwaaien', 'Coucou', 'Saludar', '挥手'],
    2.4,
    {
      'rightArm.rz':
          '0:0 .35:-152 .6:-126 .85:-160 1.1:-126 1.35:-160 '
          '1.6:-126 1.9:-150 2.4:0',
      'rightArm.rx': '0:0 .35:-10 1.9:-10 2.4:0',
      'leftArm.rz': '0:0 .4:8 1.9:8 2.4:0',
      'torso.rz': '0:0 .4:4 1.1:2 1.8:4 2.4:0',
      'head.rz': '0:0 .4:7 1.1:4 1.8:7 2.4:0',
    },
  ),
  _move(
    'clap',
    ['Clap', 'Klappen', 'Applaudir', 'Aplaudir', '鼓掌'],
    .5,
    {
      'rightArm.rx': '0:-78 .2:-82 .5:-78',
      'leftArm.rx': '0:-78 .2:-82 .5:-78',
      'rightArm.ry': '0:4 .2:29 .5:4',
      'leftArm.ry': '0:-4 .2:-29 .5:-4',
      'torso.rx': '0:3 .2:6 .5:3',
      'head.rx': '0:-3 .2:3 .5:-3',
    },
    loops: true,
  ),
  _move(
    'cheer',
    ['Cheer', 'Juichen', 'Hourra', 'Celebrar', '欢呼'],
    .9,
    {
      'root.py': '0:0 .3:6 .62:0 .9:0',
      'rightArm.rz': '0:-138 .3:-172 .62:-146 .9:-138',
      'leftArm.rz': '0:138 .3:172 .62:146 .9:138',
      'rightLeg.rz': '0:0 .3:-14 .62:0 .9:0',
      'leftLeg.rz': '0:0 .3:14 .62:0 .9:0',
      'head.rx': '0:-6 .3:-18 .62:-4 .9:-6',
    },
    loops: true,
  ),
  _move(
    'bow',
    ['Bow', 'Buigen', 'Révérence', 'Reverencia', '鞠躬'],
    2.4,
    {
      'torso.rx': '0:0 .7:54 1.5:54 2.2:0 2.4:0',
      'head.rx': '0:0 .7:14 1.5:14 2.2:0 2.4:0',
      'rightArm.rx': '0:0 .5:-58 1.6:-58 2.4:0',
      'rightArm.ry': '0:0 .5:54 1.6:54 2.4:0',
      'leftArm.rx': '0:0 .5:52 1.6:52 2.4:0',
      'leftArm.rz': '0:0 .5:14 1.6:14 2.4:0',
    },
  ),
  _move(
    'salute',
    ['Salute', 'Salueren', 'Salut', 'Saludo militar', '敬礼'],
    2,
    {
      'rightArm.rx': '0:0 .25:-142 1.5:-142 1.75:-10 2:0',
      'rightArm.ry': '0:0 .25:24 1.5:24 1.75:4 2:0',
      'head.rx': '0:0 .25:-6 1.5:-6 2:0',
      'torso.rx': '0:0 .25:-3 1.5:-3 2:0',
      'leftArm.rz': '0:0 .25:2 2:0',
    },
  ),
  _move(
    'shrug',
    ['Shrug', 'Schouders ophalen', 'Bof', 'Encogerse', '耸肩'],
    1.8,
    {
      'rightArm.rx': '0:0 .35:-40 1.2:-40 1.8:0',
      'leftArm.rx': '0:0 .35:-40 1.2:-40 1.8:0',
      'rightArm.ry': '0:0 .35:-42 1.2:-42 1.8:0',
      'leftArm.ry': '0:0 .35:42 1.2:42 1.8:0',
      'rightArm.py': '0:0 .35:1.5 .8:1 1.2:1.5 1.8:0',
      'leftArm.py': '0:0 .35:1.5 .8:1 1.2:1.5 1.8:0',
      'head.rz': '0:0 .35:14 1.2:14 1.8:0',
      'head.rx': '0:0 .35:-6 1.2:-6 1.8:0',
    },
  ),
  _move(
    'facepalm',
    ['Facepalm', 'Facepalm', 'Facepalm', 'Facepalm', '捂脸'],
    2.8,
    {
      'rightArm.rx': '0:0 .3:-128 2.2:-128 2.8:0',
      'rightArm.ry': '0:0 .3:44 2.2:44 2.8:0',
      'head.rx': '0:0 .4:24 2.2:24 2.8:0',
      'head.ry': '0:0 .7:0 1:9 1.3:-9 1.6:9 1.9:-6 2.2:0 2.8:0',
      'torso.rx': '0:0 .5:9 2.2:9 2.8:0',
      'leftArm.rx': '0:0 .5:-6 2.2:-6 2.8:0',
    },
  ),
  _move(
    'point',
    ['Point', 'Wijzen', 'Montrer', 'Señalar', '指'],
    2,
    {
      'rightArm.rx': '0:0 .15:18 .4:-94 1.5:-90 2:0',
      'rightArm.ry': '0:0 .4:16 1.5:16 2:0',
      'torso.ry': '0:0 .15:-10 .4:18 1.5:18 2:0',
      'head.ry': '0:0 .4:-14 1.5:-14 2:0',
      'leftArm.rz': '0:0 .4:24 1.5:24 2:0',
      'rightLeg.rx': '0:0 .4:-14 1.5:-14 2:0',
      'leftLeg.rx': '0:0 .4:12 1.5:12 2:0',
    },
  ),
  _move(
    'think',
    ['Think', 'Nadenken', 'Réfléchir', 'Pensar', '思考'],
    4,
    {
      'rightArm.rx': '0:-104 .4:-107 .8:-104 1.2:-107 1.6:-104 4:-104',
      'rightArm.ry': '0:42 2:42 4:42',
      'leftArm.rx': '0:-52 2:-54 4:-52',
      'leftArm.ry': '0:-56 2:-56 4:-56',
      'head.rx': '0:9 2:-8 4:9',
      'head.rz': '0:8 2:-6 4:8',
      'torso.ry': '0:3 2:-3 4:3',
    },
    loops: true,
  ),
  _move(
    'laugh',
    ['Laugh', 'Lachen', 'Rire', 'Reír', '大笑'],
    1.2,
    {
      'torso.rx': '0:12 .15:20 .3:12 .45:20 .6:12 .75:20 .9:12 1.05:16 1.2:12',
      'head.rx': '0:-16 .15:-4 .3:-16 .45:-4 .6:-20 .75:-6 .9:-16 1.2:-16',
      'rightArm.rx': '0:-50 .6:-54 1.2:-50',
      'rightArm.ry': '0:56 .6:56 1.2:56',
      'leftArm.rx': '0:-44 .6:-48 1.2:-44',
      'leftArm.ry': '0:-56 .6:-56 1.2:-56',
      'root.py': '0:0 .15:.5 .3:0 .45:.5 .6:0 .75:.5 .9:0 1.2:0',
    },
    loops: true,
  ),
  _move(
    'dab',
    ['Dab', 'Dab', 'Dab', 'Dab', '埋头舞'],
    1.8,
    {
      'rightArm.rx': '0:0 .25:-118 1.3:-118 1.8:0',
      'rightArm.ry': '0:0 .25:58 1.3:58 1.8:0',
      'leftArm.rz': '0:0 .25:130 1.3:130 1.8:0',
      'leftArm.rx': '0:0 .25:-14 1.3:-14 1.8:0',
      'head.rx': '0:0 .25:30 1.3:30 1.8:0',
      'head.ry': '0:0 .25:-26 1.3:-26 1.8:0',
      'torso.rz': '0:0 .25:-9 1.3:-9 1.8:0',
      'torso.rx': '0:0 .25:9 1.3:9 1.8:0',
      'leftLeg.rz': '0:0 .25:14 1.3:14 1.8:0',
      'rightLeg.rz': '0:0 .25:-6 1.3:-6 1.8:0',
    },
  ),
  _move(
    'headbang',
    ['Air Guitar', 'Luchtgitaar', 'Air guitar', 'Guitarra de aire', '空气吉他'],
    .6,
    {
      'torso.rx': '0:4 .3:26 .6:4',
      'head.rx': '0:-22 .3:36 .6:-22',
      'rightArm.rx': '0:-44 .15:-30 .3:-44 .45:-30 .6:-44',
      'rightArm.ry': '0:44 .3:44 .6:44',
      'leftArm.rx': '0:-82 .3:-78 .6:-82',
      'leftArm.ry': '0:30 .3:26 .6:30',
      'rightLeg.rz': '0:-13 .6:-13',
      'leftLeg.rz': '0:13 .6:13',
    },
    loops: true,
  ),
  _move(
    'groove',
    ['Groove', 'Dansen', 'Danser', 'Bailar', '律动'],
    1.6,
    {
      'root.px': '0:0 .4:-1.8 .8:0 1.2:1.8 1.6:0',
      'root.py': '0:0 .2:.9 .4:0 .6:.9 .8:0 1:.9 1.2:0 1.4:.9 1.6:0',
      'torso.rz': '0:0 .4:9 .8:0 1.2:-9 1.6:0',
      'torso.ry': '0:0 .4:-16 .8:0 1.2:16 1.6:0',
      'head.rz': '0:0 .4:-9 .8:0 1.2:9 1.6:0',
      'rightArm.rx': '0:-50 .4:-96 .8:-50 1.2:-20 1.6:-50',
      'leftArm.rx': '0:-50 .4:-20 .8:-50 1.2:-96 1.6:-50',
      'rightArm.ry': '0:18 .8:26 1.6:18',
      'leftArm.ry': '0:-18 .8:-26 1.6:-18',
      'rightLeg.rz': '0:-7 .4:-1 .8:-7 1.2:-13 1.6:-7',
      'leftLeg.rz': '0:7 .4:13 .8:7 1.2:1 1.6:7',
    },
    loops: true,
  ),
  _move(
    'robot',
    ['Robot', 'Robot', 'Robot', 'Robot', '机械舞'],
    3.2,
    {
      'rightArm.rx':
          '0:-90 .7:-90 .82:0 1.5:0 1.62:-90 2.3:-90 2.42:-150 '
          '3.08:-150 3.2:-90',
      'leftArm.rx':
          '0:0 .7:0 .82:-90 1.5:-90 1.62:-150 2.3:-150 2.42:0 '
          '3.08:0 3.2:0',
      'rightArm.rz': '0:-8 1.6:-8 3.2:-8',
      'leftArm.rz': '0:8 1.6:8 3.2:8',
      'head.ry':
          '0:0 .35:0 .45:38 1.1:38 1.22:-38 1.9:-38 2.02:0 2.7:0 '
          '2.8:20 3.08:20 3.2:0',
      'torso.ry': '0:-14 .7:-14 .82:14 1.5:14 1.62:0 2.3:0 2.42:-14 3.2:-14',
      'torso.rx': '0:0 1.5:0 1.62:12 2.3:12 2.42:0 3.2:0',
    },
    loops: true,
  ),
  _move(
    'twirl',
    ['Twirl', 'Pirouette', 'Pirouette', 'Pirueta', '旋转'],
    2.2,
    {
      'root.ry': '0:0 .3:-24 1.8:720 2.2:720',
      'root.py': '0:0 .35:0 1:3.5 1.7:0 2.2:0',
      'rightArm.rz': '0:0 .3:-60 .8:-160 1.4:-160 1.9:-70 2.2:0',
      'leftArm.rz': '0:0 .3:60 .8:160 1.4:160 1.9:70 2.2:0',
      'leftLeg.rx': '0:0 .4:0 .8:-34 1.4:-34 1.8:0 2.2:0',
      'leftLeg.ry': '0:0 .8:30 1.4:30 1.8:0 2.2:0',
    },
  ),
  _move(
    'jumping_jacks',
    [
      'Jumping Jacks',
      'Jumping jacks',
      'Jumping jacks',
      'Saltos de tijera',
      '开合跳',
    ],
    1,
    {
      'root.py': '0:0 .25:4 .5:0 .75:4 1:0',
      'rightArm.rz': '0:-8 .5:-168 1:-8',
      'leftArm.rz': '0:8 .5:168 1:8',
      'rightLeg.rz': '0:0 .5:-24 1:0',
      'leftLeg.rz': '0:0 .5:24 1:0',
    },
    loops: true,
  ),
  _move(
    'kick_dance',
    ['Kick Dance', 'Kozakkendans', 'Danse cosaque', 'Danza cosaca', '踢腿舞'],
    .8,
    {
      'root.py': '0:-3 .2:-1.4 .4:-3 .6:-1.4 .8:-3',
      'rightLeg.rx': '0:12 .2:-76 .4:12 .8:12',
      'leftLeg.rx': '0:12 .4:12 .6:-76 .8:12',
      'rightArm.rx': '0:-80 .4:-84 .8:-80',
      'leftArm.rx': '0:-74 .4:-78 .8:-74',
      'rightArm.ry': '0:58 .8:58',
      'leftArm.ry': '0:-58 .8:-58',
      'torso.rx': '0:-4 .2:-10 .4:-4 .6:-10 .8:-4',
      'head.rx': '0:4 .4:4 .8:4',
    },
    loops: true,
  ),
  _move(
    'backflip',
    ['Backflip', 'Achterwaartse salto', 'Salto arrière', 'Mortal atrás', '后空翻'],
    1.7,
    {
      'root.py': '0:0 .35:-1 .8:17 1.2:0 1.32:-1 1.7:0',
      'root.rx': '0:0 .38:0 1.18:-360 1.7:-360',
      'torso.rx': '0:0 .3:30 .5:-8 .8:26 1.2:18 1.45:6 1.7:0',
      'rightArm.rx': '0:0 .3:60 .5:-168 .8:-40 1.2:-60 1.7:0',
      'leftArm.rx': '0:0 .3:60 .5:-168 .8:-40 1.2:-60 1.7:0',
      'rightLeg.rx': '0:0 .5:14 .8:-92 1.15:-10 1.7:0',
      'leftLeg.rx': '0:0 .5:14 .8:-92 1.15:-10 1.7:0',
    },
  ),
  _move(
    'zombie',
    ['Zombie', 'Zombie', 'Zombie', 'Zombi', '僵尸'],
    2.4,
    {
      'rightArm.rx': '0:-88 .6:-96 1.2:-88 1.8:-82 2.4:-88',
      'leftArm.rx': '0:-92 .6:-84 1.2:-92 1.8:-100 2.4:-92',
      'rightArm.ry': '0:4 1.2:-4 2.4:4',
      'leftArm.ry': '0:4 1.2:-4 2.4:4',
      'torso.rz': '0:0 .6:6 1.2:0 1.8:-6 2.4:0',
      'torso.rx': '0:7 1.2:10 2.4:7',
      'head.rz': '0:16 1.2:8 2.4:16',
      'rightLeg.rx': '0:0 .6:-20 1.2:0 1.8:18 2.4:0',
      'leftLeg.rx': '0:0 .6:18 1.2:0 1.8:-20 2.4:0',
    },
    loops: true,
  ),
  _move(
    'sit',
    ['Sit', 'Zitten', "S'asseoir", 'Sentarse', '坐下'],
    4,
    {
      'root.py': '0:-10 2:-10 4:-10',
      'torso.rx': '0:-8 2:-10 4:-8',
      'rightLeg.rx': '0:-88 4:-88',
      'leftLeg.rx': '0:-88 4:-88',
      'rightLeg.ry': '0:-14 4:-14',
      'leftLeg.ry': '0:14 4:14',
      'rightArm.rx': '0:38 4:38',
      'leftArm.rx': '0:38 4:38',
      'rightArm.rz': '0:-14 4:-14',
      'leftArm.rz': '0:14 4:14',
      'head.rx': '0:4 1:8 2:4 3:0 4:4',
      'head.ry': '0:0 1:12 2:0 3:-12 4:0',
    },
    loops: true,
  ),
];
