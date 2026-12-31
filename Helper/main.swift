import Darwin
import Foundation

let args = CommandLine.arguments
guard getuid() == 0 && geteuid() == 0 else {
    fputs(InstallFailure.permission.token + "\n", stderr)
    exit(77)
}
do {
    if args.count == 4, args[1] == "--serve", let uid = uid_t(args[2]), uid >= 500, Identity.checkHash(args[3])
    {
        let host = ServiceHost(uid: uid, clientHash: args[3])
        host.start()
    } else if args.count == 3, args[1] == "--install", let uid = uid_t(args[2]) {
        try Install.enable(uid: uid)
    } else if args.count == 2, args[1] == "--remove" {
        try Install.remove()
    } else {
        exit(64)
    }
} catch {
    fputs(((error as? InstallFailure) ?? .install).token + "\n", stderr)
    exit(1)
}
