import Foundation
import NIOCore
import NIOSSH

/// What a command run on a channel of its own printed, and how it ended.
public struct SSHCommandOutput: Sendable, Equatable {
    /// The exit status; nil when the command was stopped, ended by a signal, or the server sent none.
    public let status: Int?
    public let output: Data
    public let errors: Data
    /// The command printed more than the limit. The rest was read and dropped, so the command could finish.
    public let truncated: Bool
    /// The command was still running at the deadline, and its channel was closed.
    public let timedOut: Bool

    public init(status: Int?, output: Data, errors: Data, truncated: Bool = false, timedOut: Bool = false) {
        self.status = status
        self.output = output
        self.errors = errors
        self.truncated = truncated
        self.timedOut = timedOut
    }
}

/// Runs one command on a session channel and keeps its standard output and error apart, up to a limit for both
/// together. Unlike `CollectingExecHandler`, a nonzero exit status is a result, not a failure. Standard input is
/// closed at once, so a command that reads it finishes instead of waiting. Its state is touched only on the channel's
/// event loop.
final class CapturingExecHandler: ChannelInboundHandler, @unchecked Sendable {
    typealias InboundIn = SSHChannelData

    private let command: String
    private let limit: Int
    private var promise: EventLoopPromise<SSHCommandOutput>?
    private var output = Data()
    private var errors = Data()
    private var truncated = false
    private var timedOut = false
    private var status: Int?
    private var inputClosed = false
    private var context: ChannelHandlerContext?

    init(command: String, limit: Int, promise: EventLoopPromise<SSHCommandOutput>) {
        self.command = command
        self.limit = limit
        self.promise = promise
    }

    func handlerAdded(context: ChannelHandlerContext) {
        self.context = context
        context.channel.setOption(ChannelOptions.allowRemoteHalfClosure, value: true).whenFailure { context.fireErrorCaught($0) }
    }

    func channelActive(context: ChannelHandlerContext) {
        let exec = SSHChannelRequestEvent.ExecRequest(command: command, wantReply: false)
        context.triggerUserOutboundEvent(exec).whenComplete { [weak self] result in
            switch result {
            case .success: context.close(mode: .output, promise: nil)
            case .failure(let error):
                self?.fail(error)
                context.close(promise: nil)
            }
        }
        context.fireChannelActive()
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        let channelData = unwrapInboundIn(data)
        guard case .byteBuffer(var bytes) = channelData.data else { return }
        let room = max(0, limit - output.count - errors.count)
        if bytes.readableBytes > room {
            truncated = true
        }
        let kept = bytes.readBytes(length: min(room, bytes.readableBytes)) ?? []
        switch channelData.type {
        case .channel: output.append(contentsOf: kept)
        case .stdErr: errors.append(contentsOf: kept)
        default: break
        }
    }

    func userInboundEventTriggered(context: ChannelHandlerContext, event: Any) {
        if let exit = event as? SSHChannelRequestEvent.ExitStatus {
            status = exit.exitStatus
        } else if let event = event as? ChannelEvent, event == .inputClosed {
            inputClosed = true
        } else {
            context.fireUserInboundEventTriggered(event)
            return
        }
        // Some servers leave the channel open after the command ends; its end of output and status are enough.
        if inputClosed, status != nil {
            context.close(promise: nil)
        }
    }

    func errorCaught(context: ChannelHandlerContext, error: Error) {
        fail(error)
        context.close(promise: nil)
    }

    func channelInactive(context: ChannelHandlerContext) {
        finish()
        context.fireChannelInactive()
    }

    func handlerRemoved(context: ChannelHandlerContext) {
        self.context = nil
        finish()
    }

    /// At the deadline, on the channel's event loop: answers with what was printed so far, asks the server to stop
    /// the command, and closes the channel. A server closes it only once the command has ended, so the answer does not
    /// wait for that.
    func stop() {
        timedOut = true
        finish()
        guard let context else { return }
        context.triggerUserOutboundEvent(SSHChannelRequestEvent.SignalRequest(signal: "TERM"), promise: nil)
        context.close(promise: nil)
    }

    func fail(_ error: Error) {
        guard let promise else { return }
        self.promise = nil
        promise.fail((error as? SSHError) ?? SSHError.commandFailed(String(describing: error)))
    }

    private func finish() {
        guard let promise else { return }
        self.promise = nil
        promise.succeed(SSHCommandOutput(
            status: timedOut ? nil : status,
            output: output,
            errors: errors,
            truncated: truncated,
            timedOut: timedOut
        ))
    }
}

extension SSHSession {
    /// Runs one command on a new channel of this connection, beside any shell, and returns what it printed and its exit
    /// status. Output past `limit` bytes is dropped. At the deadline, what it printed so far is returned, and the server
    /// is asked to stop the command and close its channel. A server that does not take the stop signal, such as an
    /// OpenSSH server running without root, lets the command run to its end.
    public func capture(_ command: String, limit: Int = 1 << 20, timeoutSeconds: Int64 = 30) async throws -> SSHCommandOutput {
        guard limit > 0, timeoutSeconds > 0, timeoutSeconds <= 3600 else {
            throw SSHError.invalidSettings("invalid command limit/timeout")
        }
        let promise = channel.eventLoop.makePromise(of: SSHCommandOutput.self)
        let handler = CapturingExecHandler(command: command, limit: limit, promise: promise)
        let child: Channel
        do {
            child = try await openChildChannel(timeoutSeconds: min(timeoutSeconds, 30)) { $0.pipeline.addHandler(handler) }
        } catch {
            // The handler may never have been added; its promise still needs an answer.
            channel.eventLoop.execute { handler.fail(error) }
            throw (error as? SSHError) ?? SSHError.commandFailed(String(describing: error))
        }
        let deadline = child.eventLoop.scheduleTask(in: .seconds(timeoutSeconds)) { handler.stop() }
        defer { deadline.cancel() }
        return try await withTaskCancellationHandler {
            try await promise.futureResult.get()
        } onCancel: {
            child.close(promise: nil)
        }
    }
}
