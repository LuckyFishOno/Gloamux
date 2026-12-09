import FileTransfer
import Foundation
import GloamuxNetwork
import MasterPassword
import Ssh

/// Short messages for app actions. Protocol replies and tool output can contain arbitrary text.
func message(for error: Error, fallback: String? = nil) -> String {
    switch error {
    case let error as VaultError:
        switch error {
        case .locked: return "Enter a connection password or unlock the password vault."
        case .wrongPassword: return "The master password is incorrect."
        case .notFound: return "No password is saved for this account. Enter a connection password."
        case .passwordLength: return "The master password must contain 6–50 characters."
        default: return "The vault could not be read or updated."
        }
    case let error as SSHError:
        switch error {
        case .authenticationFailed: return "SSH authentication failed. Check the username and password."
        case .signInCancelled: return "Sign-in was cancelled."
        case .connectFailed: return "Connection failed"
        case .commandFailed: return fallback ?? "Command failed."
        case .invalidSettings: return "Check the connection settings."
        case .notConnected: return "The session is disconnected."
        }
    case let error as SSHAgentError:
        if case .failed = error {
            return "Could not sign in using the SSH agent."
        }
        return error.localizedDescription
    case SSHKeyFileError.unsupported:
        return "This private key format is not supported."
    case is SSHKeyFileError,
         is SignInRefused,
         is OwnerNotConfirmed,
         is WorkspaceError:
        return error.localizedDescription
    case let error as NetworkError:
        switch error {
        case .invalidTarget: return "Check the connection settings."
        case .connectFailed: return "Connection failed"
        case .proxyFailed: return "Could not connect through the proxy."
        case .unsupportedProxy: return "This proxy type is not supported."
        }
    case let error as FTPError:
        switch error {
        case .reply(530, _): return "Sign-in failed. Check the username and password."
        case .reply(421, _): return "The file connection is closed."
        case .untrustedCertificate(let fingerprint):
            return String(format: T("Verify the server’s certificate before adding its fingerprint: %@"), fingerprint)
        default: return fallback ?? "File operation failed."
        }
    case let error as TransferError:
        switch error {
        case .localFileError: return "Could not read or write the local file."
        case .remoteError: return fallback ?? "File operation failed."
        default: return error.localizedDescription
        }
    case is CancellationError:
        return "The operation was cancelled."
    default:
        // Errors from an established NIO channel typically mean the connection has dropped.
        if fallback != "Connection failed", String(reflecting: type(of: error)).hasPrefix("NIO") {
            return "The session is disconnected."
        }
        return fallback ?? error.localizedDescription
    }
}
