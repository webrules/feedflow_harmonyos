import { Comment, IForumService, Thread, User, ThreadDetailResult, ImageViewerParam, AISummaryParam } from '../model/Models';
import { ListDataSource } from '../model/ListDataSource';
import { AvatarView } from '../components/AvatarView';
import { DatabaseManager } from '../database/DatabaseManager';
import promptAction from '@ohos.promptAction';
import { L } from '../services/AppSettings';

@Component
export struct ThreadDetailView {
  @Consume('pathStack') pathStack: NavPathStack;
  @Prop service: IForumService;
  @Prop thread: Thread; // Passed from S003
  
  @State fullThread: Thread | null = null;
  private comments: ListDataSource<Comment> = new ListDataSource<Comment>();
  @State isLoading: boolean = true;
  @State replyText: string = "";
  @State page: number = 1;
  @State totalPages: number = 1;
  @State replyingTo: Comment | null = null;
  @State isLocal: boolean = false;
  @State isRefreshing: boolean = false;

  private scroller: Scroller = new Scroller();

  aboutToAppear() {
    this.loadInitialData();
  }

  async loadInitialData() {
    // 1. Load Cache
    const db = DatabaseManager.getInstance();
    const cached: ThreadDetailResult | null = await db.getThreadDetail(this.thread.id);
    if (cached) {
        this.fullThread = cached.thread;
        this.comments.replaceAll(cached.comments);
        this.totalPages = cached.totalPages;
        this.isLocal = true;
        this.isLoading = false;
        
        // Check Bookmark Status locally
        if (this.fullThread) {
            const isBookmarked = await db.isBookmarked(this.fullThread.id);
            this.fullThread.isLiked = isBookmarked;
        }
    }
    
    // 2. Load Network
    await this.loadData();
  }

   async loadData(isRefresh: boolean = false) {
    if (isRefresh) {
        this.isRefreshing = true;
    }
    if (!this.fullThread && !isRefresh) {
        this.isLoading = true;
    }
    if (this.service && this.thread && this.service.fetchThreadDetail) {
       try {
         const result: ThreadDetailResult = await this.service.fetchThreadDetail(this.thread.id, 1);
         this.fullThread = result.thread;
         this.comments.replaceAll(result.comments);
         this.totalPages = result.totalPages;
         this.isLocal = false; // Fresh data
         
         // Save to Cache
         const db = DatabaseManager.getInstance();
         await db.saveThreadDetail(this.service.id, this.thread.community.id, this.thread.id, result);
         
         // Check Bookmark Status
         if (this.fullThread) {
             const isBookmarked = await db.isBookmarked(this.fullThread.id);
             this.fullThread.isLiked = isBookmarked;
         }
         
       } catch (e) {
         console.error('[S004] Detail Load Failed', e);
         const errorMsg = String(e);
         if (errorMsg.includes("CLOUDFLARE_BLOCKED")) {
           promptAction.showToast({
             message: L('cloudflare_blocked'),
             duration: 3000
           });
         } else {
           promptAction.showToast({
             message: L('thread_load_failed'),
             duration: 3000
           });
         }
       } finally {
         this.isRefreshing = false;
         this.isLoading = false;
       }
    } else {
      this.isRefreshing = false;
      this.isLoading = false;
    }
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Bottom }) {
        // Background
        Rect().width('100%').height('100%').fill($r('app.color.forum_background'))

        Column() {
           // Header
           this.CustomHeader()

           if (this.isLoading && !this.fullThread) {
              Column() { LoadingProgress().color($r('app.color.forum_accent')).width(40).height(40) }.height('100%').justifyContent(FlexAlign.Center)
           } else {
              Refresh({ refreshing: $$this.isRefreshing, offset: 120, friction: 100 }) {
                 List({ scroller: this.scroller }) {
                    ListItem() {
                       this.MainPostBuilder()
                    }

                    LazyForEach(this.comments, (comment: Comment) => {
                       ListItem() {
                          this.CommentRowBuilder(comment)
                       }
                    }, (comment: Comment) => comment.id)
                    
                    // Bottom Padding
                    ListItem().height(100)
                 }
                 .width('100%')
                 .layoutWeight(1)
                 .scrollBar(BarState.Auto)
                 .onReachEnd(async () => {
                     // Prevent loading more if we are currently refreshing the initial data
                     // or if we are already loading a page.
                     if (this.isLoading || this.isRefreshing) {
                         return;
                     }

                     if (this.page < this.totalPages) {
                         console.info('[S004] Loading next page comments...');
                         this.page++;
                         // Avoiding full screen loading for pagination
                         // Ideally show footer spinner.
                         if (this.service && this.thread && this.service.fetchThreadDetail) {
                              try {
                                  const result = await this.service.fetchThreadDetail(this.thread.id, this.page);
                                  if (result.comments.length > 0) {
                                      this.comments.append(result.comments);
                                  } else {
                                      console.info('[S004] No more comments.');
                                  }
                              } catch (e) {
                                  console.error('[S004] Pagination Failed', e);
                                  const errorMsg = String(e);
                                  if (errorMsg.includes("CLOUDFLARE_BLOCKED")) {
                                    promptAction.showToast({
                                      message: L('cloudflare_blocked'),
                                      duration: 3000
                                    });
                                  } else {
                                    promptAction.showToast({
                                      message: L('comments_load_failed'),
                                      duration: 3000
                                    });
                                  }
                              }
                         }
                     }
                 })
              }
              .onRefreshing(() => {
                  this.loadData(true);
              })
           }
        }
        .width('100%')
        .height('100%')

        // Scroll To Top FAB (Overlay)
        Button({ type: ButtonType.Circle }) {
          Text("↑")
            .fontSize(22)
            .fontColor($r('app.color.forum_background'))
            .fontWeight(FontWeight.Bold)
        }
        .width(52)
        .height(52)
        .backgroundColor($r('app.color.forum_accent'))
        .position({ x: '82%', y: '80%' })
        .onClick(() => {
           this.scroller.scrollToIndex(0);
        })
        .shadow({ radius: 4, color: Color.Black, offsetY: 2 })
        .zIndex(10)

        // Bottom Input Bar
        this.BottomBarBuilder()
      }
      .width('100%')
      .height('100%')
    }
    .hideTitleBar(true)
  }

  @Builder CustomHeader() {
    Row() {
        // Back Button
        Button({ type: ButtonType.Circle, stateEffect: true }) {
            Image($r('app.media.ic_public_back'))
              .width(24).height(24)
              .fillColor($r('app.color.forum_text_primary'))
        }
        .width(40).height(40)
        .backgroundColor(Color.Transparent)
        .onClick(() => {
            this.pathStack.pop();
        })

        // Home Button
        Button({ type: ButtonType.Circle, stateEffect: true }) {
            Text("🏠")
              .fontSize(20)
              .margin({ bottom: 2 })
        }
        .width(40).height(40)
        .backgroundColor(Color.Transparent)
        .onClick(() => {
            console.info('[S004] Home button clicked - navigating to index');
            this.pathStack.clear();
        })

        if (this.fullThread) {

             Row({ space: 8 }) {
                 if (!(this.service.id === 'rss' && (this.fullThread.community.id === 'hacker_podcast' || this.fullThread.community.id === 'ruanyifeng'))) {
                     AvatarView({ urlOrName: this.fullThread.author.avatar, avatarSize: 32 })
                 }
                 Column({ space: 2 }) {
                     Text(this.fullThread.title)
                        .fontSize(14)
                        .fontWeight(FontWeight.Bold)
                        .fontColor($r('app.color.forum_text_primary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                     if (!(this.service.id === 'rss' && (this.fullThread.community.id === 'hacker_podcast' || this.fullThread.community.id === 'ruanyifeng'))) {
                         Text(this.fullThread.author.username)
                            .fontSize(12)
                            .fontColor($r('app.color.forum_text_secondary'))
                     }
                 }
                 .layoutWeight(1)
                 .alignItems(HorizontalAlign.Start)
                 .justifyContent(FlexAlign.Center)
             }
             .layoutWeight(1)
             .padding({ left: 8, right: 8 })
        } else {
             Blank()
        }

        // Right Actions Group
        Row({ space: 16 }) {
            // Bookmark Button
            Stack() {
                Image(this.fullThread?.isLiked ? $r('app.media.ic_bookmark_outline') : $r('app.media.ic_bookmark_fill'))
                  .width(24).height(24)
                  .fillColor(this.fullThread?.isLiked ? $r('app.color.forum_accent') : $r('app.color.forum_text_primary'))
            }
            .width(40).height(40)
            .onClick(async () => {
                  if (!this.fullThread) return;
                  const db = DatabaseManager.getInstance();
                  if (this.fullThread.isLiked) {
                      await db.removeBookmark(this.fullThread.id);
                      this.fullThread.isLiked = false;
                      promptAction.showToast({ message: L('bookmark_removed'), duration: 1500 });
                  } else {
                      await db.addBookmark(this.fullThread, this.service.id);
                      this.fullThread.isLiked = true;
                      promptAction.showToast({ message: L('bookmark_added'), duration: 1500 });
                  }
            })
            
            // AI Summary Button
            Stack() {
                Text("✨") 
                  .fontSize(24) 
            }
            .width(40).height(40)
            .onClick(() => {
                if (this.fullThread) {
                    const param: AISummaryParam = { 
                        threadId: this.fullThread.id, 
                        content: (this.fullThread.title + "\n\n" + (this.fullThread.content || "")) 
                    };
                    this.pathStack.pushPath({ name: 'AISummaryView', param: param });
                }
            })
        }
    }
    .width('100%')
    .height(56)
    .padding({ left: 16, right: 16 })
    .backgroundColor($r('app.color.forum_background'))
    .zIndex(1)
  }

  @Builder MainPostBuilder() {
    if (this.fullThread) {
        Column({ space: 12 }) {
            // // 1. Author Info Row
            // Row({ space: 12 }) {
            //     AvatarView({ urlOrName: this.fullThread.author.avatar, avatarSize: 40 })
            //     Column({ space: 4 }) {
            //         Text(this.fullThread.author.username)
            //             .fontSize(16)
            //             .fontWeight(FontWeight.Bold)
            //             .fontColor($r('app.color.forum_text_primary'))
            //
            //         Text(this.fullThread.timeAgo)
            //             .fontSize(12)
            //             .fontColor($r('app.color.forum_text_secondary'))
            //     }
            //     .alignItems(HorizontalAlign.Start)
            // }
            // .width('100%')
            //
            // // 2. Title
            // Text(this.fullThread.title)
            //     .fontSize(22)
            //     .fontWeight(FontWeight.Bold)
            //     .fontColor($r('app.color.forum_text_primary'))
            //     .lineHeight(28)
            //     .width('100%')

            // 3. Main Content
            if (this.fullThread.content) {
                ParsedContentView({ text: this.fullThread.content })
            }
            
            Divider().color($r('app.color.forum_border')).strokeWidth(1).padding({ top: 12 })
        }
        .padding({ top: 12, bottom: 12, left: 16, right: 16 })
        .backgroundColor($r('app.color.forum_background'))
    }
  }

  @Builder CommentRowBuilder(c: Comment) {

    Row({ space: 12 }) {
        if (!(this.service.id === 'rss' && (this.thread.community.id === 'hacker_podcast' || this.thread.community.id === 'ruanyifeng'))) {
            AvatarView({ urlOrName: c.author.avatar, avatarSize: 32 })
        }
        Column({ space: 8 }) {
            Row() {
                if (!(this.service.id === 'rss' && (this.thread.community.id === 'hacker_podcast' || this.thread.community.id === 'ruanyifeng'))) {
                    Text(c.author.username).fontSize(14).fontWeight(FontWeight.Bold).fontColor($r('app.color.forum_text_primary'))
                }
                Blank()
                Text(L('reply'))
                  .fontSize(14)
                  .fontColor($r('app.color.forum_accent'))
                  .margin({ right: 12 })
                  .onClick(() => {
                      this.replyingTo = c;
                      this.replyText = `@${c.author.username} `;
                  })

            }
            .width('100%')
            
            ParsedContentView({ text: c.content })
            
            Divider().color($r('app.color.forum_border')).strokeWidth(1).padding({ top: 8 })
        }
        .layoutWeight(1)
    }
        .padding({ top: 4, bottom: 4 })
        .alignItems(VerticalAlign.Top)
    .width('100%')
    .backgroundColor($r('app.color.forum_background'))
  }

  @Builder BottomBarBuilder() {
    Column() {
        if (this.replyingTo) {
          Row() {
            Text(`正在回复 @${this.replyingTo.author.username}`)
              .fontSize(14)
              .fontColor($r('app.color.forum_text_secondary'))
              .layoutWeight(1)
            Text(L('cancel'))
              .fontSize(14)
              .fontColor($r('app.color.forum_accent'))
              .onClick(() => {
                  this.replyingTo = null;
                  this.replyText = "";
              })
          }
          .padding({ left: 16, right: 16, top: 8, bottom: 4 })
          .backgroundColor($r('app.color.forum_background'))
        }

        Divider().color($r('app.color.forum_border')).strokeWidth(1)
        Row({ space: 12 }) {
             Text("📷").fontSize(24) // Photo stub
             TextInput({ placeholder: L('reply_placeholder'), text: this.replyText })
                .layoutWeight(1)
                .backgroundColor($r('app.color.forum_card'))
                .fontColor($r('app.color.forum_text_primary'))
                .height(40)
                .borderRadius(20)
                .onChange((value) => { this.replyText = value; })
             
             Button({ type: ButtonType.Circle, stateEffect: true }) {
                Text("➤")
                  .fontSize(20)
                  .fontColor($r('app.color.forum_text_primary'))
             }
             .width(40)
             .height(40)
             .backgroundColor(this.replyText.trim().length > 0 ? $r('app.color.forum_accent') : $r('app.color.forum_card'))
             .enabled(this.replyText.trim().length > 0)
             .onClick(async () => {
                 if (this.replyText.trim().length > 0 && this.service.postComment) {
                     console.info('[S004] Sending Reply...');
                     try {
                         const tid = this.thread?.id || this.fullThread?.id || "0";
                         const success = await this.service.postComment(
                             tid, 
                             this.replyText,
                             this.replyingTo?.id
                         );
                         
                         if (success) {
                             console.info('[S004] Reply Success');
                             this.replyText = ""; // Clear
                             this.replyingTo = null;
                             
                             promptAction.showToast({ message: L('reply_success'), duration: 2000 });

                             await this.loadData(); // Refresh to see comment
                             
                             // Auto-scroll to the bottom
                             setTimeout(() => {
                                 this.scroller.scrollToIndex(this.comments.totalCount() + 1);
                             }, 800); // Increased delay for network refresh
                         } else {
                             promptAction.showToast({ message: L('reply_failed'), duration: 3000 });
                         }
                     } catch (e) {
                         console.error('[S004] Post Error', e);
                         promptAction.showToast({ message: 'Error: ' + String(e), duration: 3000 });
                     }
                 }
             })
        }
        .padding(16)
        .backgroundColor($r('app.color.forum_background'))
    }
    .width('100%')
  }

  formatHtml(content: string): string {
    return content;
  }
}

@Component
struct ParsedContentView {
  @Consume('pathStack') pathStack: NavPathStack;
  @Prop text: string;

  build() {
    Column({ space: 8 }) {
      ForEach(this.parseBlocks(this.text), (block: string, index: number) => {
        if (block.startsWith('[IMAGE:')) {
          this.ImageBuilder(block)
        } else {
          Text(block)
            .fontSize(15)
            .fontColor($r('app.color.forum_text_primary'))
            .lineHeight(30)
            .width('100%')
        }
      }, (block: string) => block)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder ImageBuilder(block: string) {
    // block format: [IMAGE:displayUrl|originalUrl]
    // Or legacy: [IMAGE:url]
    Column() {
      if (block.includes('|')) {
        this.DualImageBuilder(block)
      } else {
        this.SingleImageBuilder(block)
      }
    }
  }

  @Builder DualImageBuilder(block: string) {
    Image(this.getDisplayUrl(block))
      .width('100%')
      .objectFit(ImageFit.Contain)
      .borderRadius(8)
      .margin({ top: 8, bottom: 8 })
      .visibility(this.getDisplayUrl(block).includes('attachicons') ? Visibility.None : Visibility.Visible)
      .onClick(() => {
        const param: ImageViewerParam = { url: this.getOriginalUrl(block) };
        this.pathStack.pushPath({ name: 'ImageViewerView', param: param });
      })

    // Small icons check
    if (this.getDisplayUrl(block).includes('attachicons')) {
        Image(this.getDisplayUrl(block)).width(20).height(20).objectFit(ImageFit.Contain).margin({ right: 4 })
    }
  }

  @Builder SingleImageBuilder(block: string) {
    Image(this.getLegacyUrl(block))
      .width('100%')
      .objectFit(ImageFit.Contain)
      .borderRadius(8)
      .margin({ top: 8, bottom: 8 })
      .visibility(this.getLegacyUrl(block).includes('attachicons') ? Visibility.None : Visibility.Visible)
      .onClick(() => {
        const param: ImageViewerParam = { url: this.getLegacyUrl(block) };
        this.pathStack.pushPath({ name: 'ImageViewerView', param: param });
      })

    if (this.getLegacyUrl(block).includes('attachicons')) {
        Image(this.getLegacyUrl(block)).width(20).height(20).objectFit(ImageFit.Contain).margin({ right: 4 })
    }
  }

  private getDisplayUrl(block: string): string {
    const content = block.substring(7, block.length - 1);
    const parts = content.split('|');
    return parts[0];
  }

  private getOriginalUrl(block: string): string {
    const content = block.substring(7, block.length - 1);
    const parts = content.split('|');
    return parts.length > 1 ? parts[1] : parts[0];
  }

  private getLegacyUrl(block: string): string {
    return block.substring(7, block.length - 1);
  }

  private parseBlocks(text: string): string[] {
    if (!text) return [];

    // First, consolidate multiple consecutive newlines into a single newline
    let consolidated = text.replace(/\n\n+/g, '\n');

    const blocks: string[] = [];
    const parts = consolidated.split(/(\[IMAGE:[^\]]+\])/g);
    for (let part of parts) {
      if (part.trim().length > 0) {
        blocks.push(part.trim());
      }
    }
    return blocks;
  }
}
