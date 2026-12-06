#include <QCoreApplication>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSet>
#include <QTextStream>

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    QTextStream output(stdout);
    const QStringList arguments = app.arguments();
    if (arguments.size() != 2) {
        QTextStream error(stderr);
        error << "Expected a Codex session ID.\n";
        error.flush();
        output.flush();
        return 1;
    }

    QString session = arguments.at(1);
    QString root = QString::fromLocal8Bit(qgetenv("CODEX_HOME"));
    if (root.isEmpty()) {
        root = QDir::homePath() + QLatin1String("/.codex");
    }
    const QRegularExpression idPattern(QLatin1String("^[0-9a-fA-F-]{36}$"));
    QSet<QString> seen;
    while (idPattern.match(session).hasMatch()) {
        if (seen.contains(session)) {
            QTextStream error(stderr);
            error << "Codex session parent cycle.\n";
            error.flush();
            output.flush();
            return 1;
        }
        seen.insert(session);
        QString parent;
        bool found = false;
        const QStringList folders = QStringList() << QLatin1String("sessions")
                                                  << QLatin1String("archived_sessions");
        for (const QString &folder : folders) {
            QDirIterator paths(root + QLatin1Char('/') + folder,
                               QStringList() << (QLatin1Char('*') + session
                                                 + QLatin1String(".jsonl")),
                               QDir::Files, QDirIterator::Subdirectories);
            while (paths.hasNext()) {
                QFile file(paths.next());
                if (!file.open(QIODevice::ReadOnly)) {
                    continue;
                }
                const QJsonObject record = QJsonDocument::fromJson(file.readLine()).object();
                const QJsonObject payload = record.value(QLatin1String("payload")).toObject();
                if (record.value(QLatin1String("type")).toString() != QLatin1String("session_meta")
                    || payload.value(QLatin1String("id")).toString() != session
                ) {
                    continue;
                }
                parent = payload.value(QLatin1String("source")).toObject()
                        .value(QLatin1String("subagent")).toObject()
                        .value(QLatin1String("thread_spawn")).toObject()
                        .value(QLatin1String("parent_thread_id")).toString();
                found = true;
                break;
            }
            if (found) {
                break;
            }
        }
        if (!idPattern.match(parent).hasMatch()) {
            break;
        }
        session = parent;
    }
    output << session << '\n';
    output.flush();
    return 0;
}
