import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';

void main() {
  final setting=<String,dynamic>{'scene_skeleton':{'major_regions':[
    {'parent_scenes':[{'name':'临时营地','child_scenes':[
      {'scene_id':'cove','name':'避风凹地','local_name':'避风凹地'},
    ]}]}]}};
  test('Location HUD shows the concrete place rather than its parent camp', () {
    expect(novelLocationHudTitle(location:'避风凹地',worldSetting:setting,
      currentSceneId:'cove',mapSceneId:'cove',currentSceneName:'避风凹地'),'避风凹地');
  });
  test('New runtime place is visible when current IDs agree', () {
    expect(novelLocationHudTitle(location:'临时营地',worldSetting:setting,
      currentSceneId:'reef',mapSceneId:'reef',currentSceneName:'礁盘水洼边'),'礁盘水洼边');
  });
  test('Stale map cannot overwrite a new location', () {
    expect(novelLocationHudTitle(location:'礁盘水洼边',worldSetting:setting,
      currentSceneId:'reef',mapSceneId:'cove',currentSceneName:'避风凹地'),'礁盘水洼边');
  });
  test('Environmental suffixes do not displace an exact scene name', () {
    expect(novelLocationHudTitle(location:'礁盘水洼边，潮水正在退去',worldSetting:setting,
      currentSceneName:'礁盘水洼边'),'礁盘水洼边');
  });
}
