import Darwin
import Foundation

let args = CommandLine.arguments
guard getuid() == 0 && geteuid() == 0 else {
    fputs("需要 macOS 管理员授权。\n", stderr)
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
    fputs(error.localizedDescription + "\n", stderr)
    exit(1)
}
