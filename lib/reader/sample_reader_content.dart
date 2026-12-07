import 'package:book/common/app_log.dart';
import 'package:book/common/local_store.dart';
import 'package:book/data/repositories/book_repository.dart';
import 'package:book/entity/book.dart';
import 'package:book/entity/chapter_toc_entry.dart';
import 'package:book/reader/novel_content_repository.dart';

/// Original, bundled text for checking the integrated reader without a source
/// server. This is clearly labeled as a local sample, not platform content.
class SampleReaderContent implements NovelContentRepository {
  const SampleReaderContent();

  static const sourceUrl = 'sample://integrated-reader';
  static const bookId = 'sample:mountain-letter';
  static const _seedKey = 'reader_v2:sample_seeded';

  static Book createBook() => Book(
    id: bookId,
    name: '山海来信 · 本地示例',
    author: '阅读器体验',
    description:
        '用于体验融合阅读器的原创本地示例，共三章。'
        '无需联网，可测试翻页、目录、字号、书签、划线和续读。',
    category: '本地示例',
    sourceUrl: sourceUrl,
    originName: '本地示例',
    readingChapter: _titles.first,
    latestChapter: _titles.last,
  );

  static Future<void> seedFirstRun() async {
    if (SpUtil.getBool(_seedKey)) return;
    try {
      if ((await BookRepository.instance.getShelf(0)).isEmpty) {
        await BookRepository.instance.addToShelf(0, createBook());
      }
      await SpUtil.putBool(_seedKey, true);
    } on Object catch (error) {
      AppLog.w('Reader', 'sample book setup failed', error: error);
    }
  }

  @override
  Future<List<ChapterTocEntry>> loadCatalog(Book book) async => [
    for (var i = 0; i < _titles.length; i++)
      ChapterTocEntry(
        id: '$bookId:$i',
        title: _titles[i],
        url: '$sourceUrl/$i',
        hasBody: true,
        ord: i,
      ),
  ];

  @override
  Future<String> loadChapter(Book book, ChapterTocEntry chapter) async {
    final index = chapter.ord;
    if (index < 0 || index >= _bodies.length) {
      throw RangeError.index(index, _bodies, 'chapter');
    }
    return _bodies[index];
  }

  static const _titles = ['第一章 海边的邮局', '第二章 山路上的灯', '第三章 回信'];
  static const _bodies = [
    '''清晨，潮水刚刚退下去。许遥把邮局的木门推开时，门边的铜铃响了一声。海风带着盐和雨的气味，从空荡荡的街道穿过去。
小镇只有这一间邮局。柜台是旧的，墙上的钟也是旧的，只有窗台那盆薄荷，每一天都长出一点新叶子。许遥总在开门以后先给它浇水，再把当天的信分进木格里。
今天没有报纸，也没有包裹。送信的车只留下一个蓝色布袋，布袋底下躺着一封没有邮票的信。信封上没有姓名，只写着一句话：请交给山顶最后一盏灯。
许遥拿着信，站到门口向北望去。山在晨雾里，一条石阶从镇外一直伸进看不清的地方。他在这里住了二十年，却从来没听说过山上还有人家。
“你父亲知道那条路。”隔壁卖早餐的林婆婆说。她把一碗热粥放在窗边，“以前下大雨，海上看不见岸，他就到山上去。”
许遥想起父亲留下的工作笔记。那些纸页被潮气泡得发黄，里面记着信件编号、渡船班次和修门的账目。他一直觉得，那只是一本再普通不过的账。
中午没有客人。他从抽屉里找出笔记，一页页翻过去，终于在末尾发现一幅很小的地图。地图上画着海湾、邮局和一段折来折去的山路。路的尽头，是一个用铅笔描了两遍的圆。
圆的旁边写着：天黑以前，记得添油。
许遥把那句话读了很久。他忽然意识到，有些事情并不是被人忘记了，只是还没有等到下一个愿意继续做的人。
傍晚前，他把窗上的营业牌翻到背面，在桌上留了一张字条。林婆婆追出来，递给他一只小手电和两个刚蒸好的包子。
“山路滑，慢慢走。”她说。
许遥把信收进胸前的口袋，沿着海堤向山脚走去。远处，一艘归港的小船正在雾里寻找航道。''',
    '''石阶比地图上画的长得多。走到第三个转弯时，镇上的屋顶已经缩成了一片灰白的方格，海面却越铺越宽，像一张还没有写字的纸。
许遥在路边发现一只铁皮箱。箱盖锈住了，他费了一点力气才打开。里面放着半瓶灯油、一卷棉线和一双尺寸很大的手套。
那是父亲的手套。他认得食指上的补丁。小时候，父亲戴着这双手套修自行车，也戴着它替邮局重新挂好被台风吹断的招牌。
再往上走，石阶消失了，只剩一条被草盖住的小径。天色一点点暗下来，许遥开始担心自己找错了地方。他停下来听，除了风声，还有一种很轻的金属碰撞声。
循着声音，他看见一座矮小的石屋。屋顶缺了一角，门没有锁。窗边挂着一只铜铃，和邮局门上的那只很像。风穿过破损的屋檐，把铃舌轻轻推向一边。
屋里没有人。正中央放着一盏旧航标灯，玻璃罩蒙着厚厚的灰。灯座下面压着一本访客簿，第一页写着一个陌生的名字，第二页、第三页，都是小镇上的人。
许遥翻到最后几页，看见父亲的字：六月十九日，补好东侧窗。七月三日，更换灯芯。八月十二日，北风，灯亮。
这座屋子不是谁的家。那盏灯也没有正式的名字。它只是小镇上的人，在很多年前一起留下的一个约定：大雾的夜晚，山顶总要有一点光。
许遥擦净玻璃，把灯油倒进去，照着笔记上的办法修好灯芯。第一次点火没有成功，第二次，火苗忽地站了起来，随后稳稳地亮成一个温暖的圆。
他终于拆开那封信。里面只有一张薄纸：我已经离开这里很久。今天路过海湾，又看见了山上的灯。谢谢你们一直记得回家的路。
信没有署名。许遥走到窗边，海面上的船已成了小小的黑影。镇上的灯依次亮起来，一盏接着一盏，像是有人正在远处慢慢展开一封回信。''',
    '''第二天，许遥比平时晚了一点开门。门外已经站着几个邻居。有人提着梯子，有人抱着一卷新电线，林婆婆则端来一大壶热茶。
“听说山上的窗坏了。”修船的赵叔说。他没有问许遥昨晚去了哪里，也没有问那封信是谁写的，只把工具箱轻轻放在门口。
许遥把访客簿摆上柜台。大家围着它，一页一页地看。有的人找到了年轻时的签名，有的人才知道，自己熟悉的小镇，原来还有这样一段没有讲完的故事。
上午的阳光落在那些发黄的纸页上。许遥第一次觉得，邮局不只是收信和寄信的地方。那些没说出口的感谢，来不及兑现的约定，也会暂时停在这里，等待有人接手。
接下来的几个周末，大家轮流上山。石屋换了新窗，屋顶补好了，路边的杂草也被清出一条窄道。有人建议给灯装上自动开关，也有人坚持每个月仍要上去看看。
“机器能记住时间，”林婆婆说，“人还得记住彼此。”
许遥在邮局里添了一只新的木格。标签上写着：山海来信。他没有期待每天都能收到信，只觉得有些话，如果有一个可以送达的地方，说出来就不会那么困难。
第一封新信来自镇上的小学。孩子们画了一座歪歪扭扭的山，一片很大的海，还有一盏比太阳更大的灯。信的最后，他们问：灯会不会也觉得孤单？
许遥想了想，在背面写道：不会。因为每一次有人看见它，它就知道，有人正在路上。
冬天来临以前，邮局换了一块新招牌。旧招牌没有扔，被挂在石屋的门里。许遥把父亲的手套洗干净，补好另一个小洞，放回山路边的铁皮箱。
那封没有邮票的信，则被夹在访客簿的最后。许遥没有再去寻找寄信的人。他知道，不是每一封信都需要知道来处，也不是每一份感谢，都必须等到回答才算抵达。
夜色降临时，海风依然穿过小镇。邮局的铜铃响了一声，山上的灯亮了。
而明天，还有新的信要送。''',
  ];
}
