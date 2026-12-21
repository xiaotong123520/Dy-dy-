// DYLiteDownload.h
// DYLite 下载模块：无水印视频 / 封面 / 背景音乐 / 自定义解析 / 长按菜单。
//
// 配置键（全部默认关，缺省值一律 NO / 空）：
//   tool.download   BOOL    总开关：下载、封面、音乐、长按菜单均受其控制
//   tool.parser     BOOL    自定义解析开关（默认关）
//   tool.parserURL  String  用户自填的解析接口模板，必须含 {url} 占位符，
//                           例如 https://example.com/parse?url={url}
//                           本模块不内置任何接口地址或 Key，也不上传 Cookie。
//
// 依赖 DYLiteCore.h 提供的：
//   BOOL DYLBool(NSString *, BOOL);
//   NSString *DYLString(NSString *);
//   id DYLGet(id, NSString *);            // 安全 KVC 探测，失败返回 nil
//   UIViewController *DYLTopVC(void);
//   void DYLToast(NSString *);
//
// 无 Substrate / 无 Hook 框架依赖：长按手势通过扫描播放 View 并附加
// UILongPressGestureRecognizer 实现（另对 -[UIView didMoveToWindow]
// 做一次 ObjC runtime 方法交换，仅用于发现新出现的播放 View）。

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface DYLiteDownload : NSObject

/// 安装模块：启动播放 View 扫描（长按菜单）。
/// 可重复调用，内部只真正安装一次。所有功能仍受 tool.download 控制，
/// 开关关闭时手势不响应、下载入口直接提示，不做任何网络请求。
+ (void)install;

/// 设置当前正在播放的作品模型（私有类实例，类型未知，按 id 处理）。
/// 由宿主/其它模块在切换作品时调用；弱引用持有，不延长其生命周期。
/// 传 nil 可清空。未设置时下载会先尝试从播放 View 的响应链反查模型，
/// 仍找不到则弹窗说明探测失败的原因。
+ (void)setCurrentModel:(nullable id)model;

/// 下载当前视频（无水印优先：探测 video / playAddr / downloadAddr /
/// bitRate / urlList 等字段，取最高码率 URL），NSURLSession 下载后
/// 存入系统相册（Photos）。带进度 toast。
/// 若 tool.parser 开启且模板有效，先走用户自填的解析接口，
/// 失败则回退到本地模型探测结果。
+ (void)downloadCurrent;

/// 保存当前作品封面到相册（探测 cover / originCover / dynamicCover）。
+ (void)downloadCover;

/// 导出当前作品背景音乐：下载到临时目录后弹出系统分享面板，
/// 由用户选择保存到「文件」或其它 App。
+ (void)downloadMusic;

@end

NS_ASSUME_NONNULL_END
