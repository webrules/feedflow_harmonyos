import { Thread, IForumService, BookmarkEntry, ThreadDetailParam } from '../model/Models';
import { ListDataSource } from '../model/ListDataSource';
import { DatabaseManager } from '../database/DatabaseManager';
import { ForumManager } from '../model/ForumManager';
import { AvatarView } from '../components/AvatarView';
import { AppSettings, L } from '../services/AppSettings';

@Component
export struct BookmarksView {
  @Consume('pathStack') pathStack: NavPathStack;
  private bookmarks: ListDataSource<BookmarkEntry> = new ListDataSource<BookmarkEntry>();
  @State isLoading: boolean = true;
  
  aboutToAppear() {
    this.loadBookmarks();
  }
  
  async loadBookmarks() {
    this.isLoading = true;
    try {
      const db = DatabaseManager.getInstance();
      this.bookmarks.replaceAll(await db.getBookmarkedThreads());
    } catch (e) {
      console.error('[Bookmarks] Load failed', e);
    }
    this.isLoading = false;
  }
  
  private getServiceName(serviceId: string): string {
    const service = ForumManager.getService(serviceId);
    return service?.name || serviceId;
  }
  
  private getService(serviceId: string): IForumService | null {
    return ForumManager.getService(serviceId);
  }

  build() {
    NavDestination() {
      Column() {
        // Header
        Row() {
          Button(L('close'))
            .type(ButtonType.Normal)
            .fontColor($r('app.color.forum_accent'))
            .fontSize(17)
            .backgroundColor(Color.Transparent)
            .onClick(() => {
              this.pathStack.pop();
            })
          
          Blank()
          
          Text(L('bookmarks'))
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.forum_text_primary'))
          
          Blank()
          
          // Invisible placeholder for centering
          Text(L('close'))
            .fontSize(17)
            .opacity(0)
        }
        .width('100%')
        .height(56)
        .padding({ left: 16, right: 16 })
        .backgroundColor($r('app.color.forum_card'))
        
        // Content
        if (this.isLoading) {
          Column() {
            LoadingProgress()
              .width(40)
              .height(40)
              .color($r('app.color.forum_accent'))
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.bookmarks.totalCount() === 0) {
          // Empty State
          Column({ space: 16 }) {
            Text("📑")
              .fontSize(64)
              .opacity(0.5)
            Text(L('no_bookmarks'))
              .fontSize(17)
              .fontColor($r('app.color.forum_text_secondary'))
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          // Bookmark List
          List() {
            LazyForEach(this.bookmarks, (item: BookmarkEntry) => {
              ListItem() {
                this.BookmarkRow(item.thread, item.serviceId)
              }
              .onClick(() => {
                const service = this.getService(item.serviceId);
                if (service) {
                  const param: ThreadDetailParam = { thread: item.thread, service: service };
                  this.pathStack.pushPath({ 
                    name: 'ThreadDetailView', 
                    param: param
                  });
                }
              })
            }, (item: BookmarkEntry) => item.thread.id)
          }
          .width('100%')
          .layoutWeight(1)
          .padding({ left: 16, right: 16, top: 12 })
          .divider({ strokeWidth: 0.5, color: $r('app.color.forum_border') })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.forum_background'))
    }
    .hideTitleBar(true)
  }
  
  @Builder BookmarkRow(thread: Thread, serviceId: string) {
    Column({ space: 8 }) {
      // Service badge and time
      Row() {
        Text(this.getServiceName(serviceId))
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.forum_accent'))
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .backgroundColor($r('app.color.forum_accent_light'))
          .borderRadius(4)
        
        Blank()
        

      }
      .width('100%')
      
      // Title
      Text(thread.title)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.forum_text_primary'))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      
      // Author and stats - hide for specific RSS feeds

      Row() {
        if (!(serviceId === 'rss' && (thread.community.id === 'hacker_podcast' || thread.community.id === 'ruanyifeng'))) {
          AvatarView({ urlOrName: thread.author.avatar, avatarSize: 20 })
          Text(thread.author.username)
            .fontSize(12)
            .fontColor($r('app.color.forum_text_secondary'))
            .margin({ left: 6 })
        }
        
        Blank()
        
        Row({ space: 12 }) {
          Row({ space: 4 }) {
            Text("👍")
              .fontSize(11)
            Text(`${thread.likeCount}`)
              .fontSize(11)
              .fontColor($r('app.color.forum_text_secondary'))
          }
          Row({ space: 4 }) {
            Text("💬")
              .fontSize(11)
            Text(`${thread.commentCount}`)
              .fontSize(11)
              .fontColor($r('app.color.forum_text_secondary'))
          }
        }
      }
      .width('100%')
    }
    .padding(16)
    .backgroundColor($r('app.color.forum_card'))
    .borderRadius(12)
    .border({ width: 1, color: $r('app.color.forum_border') })
    .margin({ bottom: 12 })
  }
}
