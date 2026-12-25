#define _GNU_SOURCE

#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/prctl.h>
#include <sys/socket.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <termios.h>
#include <time.h>
#include <unistd.h>

static int
write_all(int descriptor, const char *buffer, size_t length)
{
    while (length > 0) {
        ssize_t written = write(descriptor, buffer, length);

        if (written < 0) {
            if (errno == EINTR)
                continue;
            return -1;
        }
        if (written == 0)
            return -1;
        buffer += written;
        length -= (size_t)written;
    }
    return 0;
}

static int
open_pty(int *master, int *slave)
{
    struct winsize size = { .ws_row = 24, .ws_col = 80 };
    char name[64];
    int master_fd;
    unsigned int ptn = 0;

    master_fd = open("/dev/ptmx", O_RDWR | O_NOCTTY | O_CLOEXEC);
    if (master_fd < 0)
        return -1;
    if (unlockpt(master_fd) < 0 || ioctl(master_fd, TIOCGPTN, &ptn) < 0) {
        close(master_fd);
        return -1;
    }
    snprintf(name, sizeof(name), "/dev/pts/%u", ptn);
    *slave = open(name, O_RDWR | O_NOCTTY | O_CLOEXEC);
    if (*slave < 0) {
        close(master_fd);
        return -1;
    }
    ioctl(*slave, TIOCSWINSZ, &size);
    *master = master_fd;
    return 0;
}

static void
run_shell(int slave)
{
    const char *shell = getenv("SHELL");
    const char *program;

    signal(SIGPIPE, SIG_DFL);
    signal(SIGCHLD, SIG_DFL);
    prctl(PR_SET_PDEATHSIG, SIGHUP);
    if (!shell || !*shell)
        shell = access("/bin/ash", X_OK) == 0 ? "/bin/ash" : "/bin/sh";
    program = strrchr(shell, '/');
    program = program ? program + 1 : shell;
    setsid();
    ioctl(slave, TIOCSCTTY, 0);
    dup2(slave, STDIN_FILENO);
    dup2(slave, STDOUT_FILENO);
    dup2(slave, STDERR_FILENO);
    if (slave > STDERR_FILENO)
        close(slave);
    if (!getenv("PATH"))
        setenv("PATH", "/bin:/sbin:/usr/bin:/usr/sbin", 0);
    if (!getenv("TERM"))
        setenv("TERM", "linux", 0);
    setenv("PS1", "pecm30 # ", 0);
    execl(shell, program, "-i", (char *)NULL);
    _exit(127);
}

static void
relay_session(int client, int master)
{
    char buffer[4096];

    for (;;) {
        struct pollfd items[2] = {
            { .fd = client, .events = POLLIN },
            { .fd = master, .events = POLLIN },
        };
        int result = poll(items, 2, -1);

        if (result < 0) {
            if (errno == EINTR)
                continue;
            break;
        }
        if (items[0].revents & (POLLIN | POLLHUP | POLLERR)) {
            ssize_t length = read(client, buffer, sizeof(buffer));

            if (length <= 0) {
                if (length < 0 && errno == EINTR)
                    continue;
                break;
            }
            if (write_all(master, buffer, (size_t)length) < 0)
                break;
        }
        if (items[1].revents & (POLLIN | POLLHUP | POLLERR)) {
            ssize_t length = read(master, buffer, sizeof(buffer));

            if (length <= 0) {
                if (length < 0 && errno == EINTR)
                    continue;
                break;
            }
            if (write_all(client, buffer, (size_t)length) < 0)
                break;
        }
    }
}

static void
serve_client(int client)
{
    int master, slave;
    pid_t shell;
    int attempt;

    signal(SIGCHLD, SIG_DFL);
    signal(SIGPIPE, SIG_IGN);
    if (open_pty(&master, &slave) < 0) {
        close(client);
        _exit(1);
    }
    shell = fork();
    if (shell < 0) {
        close(client);
        close(master);
        close(slave);
        _exit(1);
    }
    if (shell == 0) {
        close(client);
        close(master);
        run_shell(slave);
    }
    close(slave);
    relay_session(client, master);
    close(client);
    close(master);
    kill(shell, SIGHUP);
    for (attempt = 0; attempt < 100; attempt++) {
        pid_t result = waitpid(shell, NULL, WNOHANG);

        if (result == shell || (result < 0 && errno == ECHILD))
            _exit(0);
        {
            struct timespec delay = { .tv_sec = 0, .tv_nsec = 10000000 };

            nanosleep(&delay, NULL);
        }
    }
    kill(shell, SIGKILL);
    waitpid(shell, NULL, 0);
    _exit(0);
}

static int
parse_port(const char *text)
{
    char *end = NULL;
    long value;

    errno = 0;
    value = strtol(text, &end, 10);
    if (errno || !end || *end != '\0' || value < 1 || value > 65535)
        return -1;
    return (int)value;
}

int
main(int argc, char **argv)
{
    struct sockaddr_in address = {
        .sin_family = AF_INET,
        .sin_addr.s_addr = htonl(INADDR_ANY),
    };
    int port = 23;
    int server;
    int reuse = 1;

    if (argc > 2) {
        fprintf(stderr, "usage: %s [PORT]\n", argv[0]);
        return 2;
    }
    if (argc == 2) {
        port = parse_port(argv[1]);
        if (port < 0) {
            fprintf(stderr, "tcpshell: invalid port: %s\n", argv[1]);
            return 2;
        }
    }
    signal(SIGPIPE, SIG_IGN);
    signal(SIGCHLD, SIG_IGN);
    server = socket(AF_INET, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (server < 0) {
        perror("tcpshell: socket");
        return 1;
    }
    setsockopt(server, SOL_SOCKET, SO_REUSEADDR, &reuse, sizeof(reuse));
    address.sin_port = htons((unsigned short)port);
    if (bind(server, (struct sockaddr *)&address, sizeof(address)) < 0) {
        perror("tcpshell: bind");
        close(server);
        return 1;
    }
    if (listen(server, 8) < 0) {
        perror("tcpshell: listen");
        close(server);
        return 1;
    }
    fprintf(stderr, "tcpshell: listening on port %d\n", port);
    for (;;) {
        int client = accept4(server, NULL, NULL, SOCK_CLOEXEC);
        pid_t child;

        if (client < 0) {
            if (errno == EINTR)
                continue;
            perror("tcpshell: accept");
            break;
        }
        child = fork();
        if (child == 0) {
            close(server);
            serve_client(client);
        }
        if (child < 0)
            perror("tcpshell: fork");
        close(client);
    }
    close(server);
    return 1;
}
