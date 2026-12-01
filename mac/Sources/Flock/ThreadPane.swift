import FlockCore
import SwiftUI

/// Slack's right-hand thread pane. Replying here resumes the agent with your note and posts its answer back into the thread.
struct ThreadPane: View {
    @Bindable var model: AppModel
    var postId: String

    var body: some View {
        if let post = model.data.posts.first(where: { $0.id == postId }) {
            let t = model.thread(post.threadId)
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Thread").font(Typeface.lato(16, .black)).foregroundStyle(Palette.text).accessibilityAddTraits(.isHeader)
                        Text("#review · \(post.project)").font(Typeface.lato(12)).foregroundStyle(Palette.muted).lineLimit(1)
                    }
                    Spacer()
                    IconButton(symbol: "xmark", label: "Close thread") { model.threadPost = nil }
                        .keyboardShortcut(.cancelAction)
                }
                .padding(.horizontal, 16)
                .frame(height: Metrics.header + 6)
                .overlay(alignment: .bottom) { Rectangle().fill(Palette.rule).frame(height: 1) }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ReviewCard(model: model, post: post, inThread: true)
                        HStack(spacing: 8) {
                            Button { model.approve(post.id) } label: {
                                Label(post.status == .approved ? post.closedLabel : post.closeLabel, systemImage: "checkmark")
                            }
                            .buttonStyle(FlockButton(kind: post.status == .approved || post.kind != .finished ? .secondary : .primary, compact: true))
                            if !post.files.isEmpty {
                                Button("Show changes") { Task { model.changes = await Changes.load(for: post) } }
                                    .buttonStyle(FlockButton(compact: true))
                            }
                        }
                        .padding(.leading, 20 + Metrics.avatar + 8)
                        .padding(.bottom, 8)
                        if !post.replies.isEmpty {
                            HStack(spacing: 10) {
                                Text("\(post.replies.count) \(post.replies.count == 1 ? "reply" : "replies")")
                                    .font(Typeface.lato(13)).foregroundStyle(Palette.muted)
                                Rectangle().fill(Palette.rule).frame(height: 1)
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 6)
                        }
                        ForEach(Array(post.replies.enumerated()), id: \.element.id) { i, r in
                            let header = i == 0 || post.replies[i - 1].fromAgent != r.fromAgent || r.at.timeIntervalSince(post.replies[i - 1].at) > 300
                            MessageFrame(who: r.fromAgent ? .agent(post.provider) : .you,
                                         name: r.fromAgent ? post.provider.name : Avatar.yourName, at: r.at, header: header) {
                                VStack(alignment: .leading, spacing: 4) {
                                    MarkdownText(text: r.text, limit: r.fromAgent ? 30 : 12)
                                    if r.fromAgent, !r.files.isEmpty {
                                        Label("\(r.files.count) \(r.files.count == 1 ? "file" : "files") changed", systemImage: "doc")
                                            .labelStyle(TightLabel())
                                            .font(Typeface.lato(12)).foregroundStyle(Palette.muted)
                                    }
                                }
                            }
                        }
                        if let t, t.state == .working, model.data.replyTargets[t.id] == post.id {
                            HStack(spacing: 8) {
                                TypingDots()
                                Text("\(post.provider.name) is working on your reply" + (t.activity.map { " · \($0)" } ?? ""))
                                    .font(Typeface.small).foregroundStyle(Palette.muted).lineLimit(1)
                            }
                            .padding(.leading, 20 + Metrics.avatar + 8)
                            .padding(.vertical, 8)
                        }
                        Color.clear.frame(height: 8)
                    }
                }
                .bottomAnchored(!post.replies.isEmpty)
                .id(postId)
                if let t {
                    ComposerArea(model: model, thread: t, replyTo: post.id)
                } else {
                    Notice(symbol: "questionmark.folder", text: "The conversation behind this post is gone, so a reply has nowhere to go.",
                           action: "Close") { model.threadPost = nil }
                        .padding(16)
                }
            }
            .background(Palette.background)
        } else {
            EmptyState(symbol: "bubble.left", title: "Thread not found", detail: "This post was removed.")
        }
    }
}
