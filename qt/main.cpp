#include <QtWidgets>
#include <QAudioInput>
#include <QAudioOutput>
#include <QWebSocket>
#include "mixer.h"
#include "vault.h"

static QAudioFormat format(const QAudioDeviceInfo &device,bool stereo){
    QAudioFormat f;
    f.setCodec("audio/pcm");f.setSampleSize(16);f.setByteOrder(QAudioFormat::LittleEndian);
    f.setSampleType(QAudioFormat::SignedInt);
    for(int rate:{48000,44100,16000,32000})for(int count:{stereo?2:1,stereo?1:2}){
        f.setChannelCount(count);f.setSampleRate(rate);
        if(device.isFormatSupported(f))return f;
    }
    return {};
}

class Chat final:public QWidget {
    QWebSocket socket{"https://voice.hypego.dev"};
    QTimer clock,timeout;
    std::unique_ptr<Mixer> mixer;
    std::unique_ptr<QAudioInput> input;
    std::unique_ptr<QAudioOutput> output;
    QIODevice *speaker=nullptr;
    QByteArray capture,pending,token,credential;
    bool opus=false,waiting=false,active=false;
    int phase=0,count=0,sum=0;
    QLineEdit code;
    QLabel status{"Не подключено"},nearby,tip;
    QPushButton join{"Подключиться"},mic{"Микрофон"},sound{"Звук"},forget{"Забыть игрока"};
    QSlider volume{Qt::Horizontal};

    void updateUi(){
        code.setVisible(!active && token.isEmpty());
        forget.setVisible(!active && !token.isEmpty());
        join.setText(active?"Отключиться":"Подключиться");
        mic.setVisible(active);sound.setVisible(active);
        mic.setText(mic.isChecked()?"Включить микрофон":"Выключить микрофон");
        sound.setText(sound.isChecked()?"Включить звук":"Выключить звук");
        tip.setText(active?"Радиус слышимости · 32 блока":token.isEmpty()?
            "Введите /voice в чате Minecraft и укажите пять цифр":"Игрок привязан · Войдите в Minecraft");
    }
    void stop(const QString &reason){
        if(!active)return;
        active=false;clock.stop();timeout.stop();
        socket.abort();
        if(input)input->stop();
        if(output)output->stop();
        input.reset();output.reset();mixer.reset();
        capture.clear();pending.clear();credential.clear();
        phase=count=sum=0;opus=false;waiting=false;
        nearby.clear();status.setText(reason);updateUi();
    }
    void record(QIODevice *device){
        const auto f=input->format();
        QByteArray data=device->readAll();
        if(waiting||mic.isChecked())return;
        const int stride=f.channelCount()*2;
        for(int i=0;i+stride<=data.size();i+=stride){
            int16_t v;std::memcpy(&v,data.constData()+i,2);
            sum+=v;count++;phase+=16000;
            if(phase<f.sampleRate())continue;
            phase-=f.sampleRate();v=int16_t(sum/count);count=sum=0;
            capture.append(reinterpret_cast<const char*>(&v),2);
            if(capture.size()==640){
                auto packet=mixer->send(capture,opus);capture.clear();
                if(!packet.isEmpty() && socket.bytesToWrite()<15360)socket.sendBinaryMessage(packet);
            }
        }
    }
    bool audio(){
        auto in=QAudioDeviceInfo::defaultInputDevice(),out=QAudioDeviceInfo::defaultOutputDevice();
        auto f=format(in,false),g=format(out,true);
        if(!f.isValid()||!g.isValid())return false;
        input=std::make_unique<QAudioInput>(in,f);
        output=std::make_unique<QAudioOutput>(out,g);
        input->setBufferSize(f.bytesForDuration(80000));
        output->setBufferSize(g.bytesForDuration(80000));
        output->setVolume(sound.isChecked()?0:volume.value()/100.);
        speaker=output->start();
        auto *device=input->start();
        if(!speaker||!device)return false;
        connect(device,&QIODevice::readyRead,this,[this,device]{if(active && input)record(device);});
        clock.start(5);
        return true;
    }
    void play(){
        if(!output||!input)return;
        if(input->state()==QAudio::StoppedState || output->state()==QAudio::StoppedState){
            stop("Проверьте доступ к аудиоустройству");return;
        }
        auto f=output->format();
        int size=f.bytesForDuration(20000);
        for(int i=0;i<4 && output->bytesFree()>=size;i++){
            if(pending.isEmpty())pending=mixer->render(f.sampleRate(),f.channelCount());
            auto n=speaker->write(pending);
            if(n<0){stop("Ошибка воспроизведения");return;}
            pending.remove(0,int(n));
            if(!pending.isEmpty())break;
        }
    }
    void roster(const QString &message){
        if(!active)return;
        auto obj=QJsonDocument::fromJson(message.toUtf8()).object();
        if(!obj["name"].isString()){stop("Ошибка ответа сервера");return;}
        timeout.stop();
        if(obj.contains("token")){
            token=obj["token"].toString().toLatin1();
            if(vault("save",token).isEmpty())tip.setText("Привязка сохранена до закрытия приложения");
        }
        waiting=obj["waiting"].toBool();opus=obj["codec"]=="opus1";
        if(waiting){capture.clear();mixer->clear();}
        auto peers=obj["near"].toObject();QStringList names;
        for(auto v:peers)names<<v.toString();
        mixer->roster(peers,obj["pan"].toObject());
        if(!input && !waiting && !audio()){stop("Проверьте микрофон и динамики");return;}
        status.setText(waiting?"Вернитесь в Minecraft":obj["name"].toString()+"  ·  В эфире  ·  "+(opus?"Opus":"PCM"));
        nearby.setText(names.isEmpty()?"Пока никого рядом":"Рядом  ·  "+names.join(", "));
    }
public:
    Chat(){
        setWindowTitle("HypeVoice");setWindowIcon(QIcon(":/icon.png"));
        resize(620,590);setMinimumWidth(490);
        auto *layout=new QVBoxLayout(this);layout->setContentsMargins(32,26,32,28);layout->setSpacing(14);
        auto *title=new QLabel("HypeVoice");title->setStyleSheet("font-size:30px;font-weight:700");
        layout->addWidget(title);
        status.setTextFormat(Qt::PlainText);nearby.setTextFormat(Qt::PlainText);
        status.setAlignment(Qt::AlignCenter);status.setMinimumHeight(155);
        status.setStyleSheet("border-image:url(:/land.png);color:white;font-weight:700;font-size:21px;padding-top:68px");
        layout->addWidget(&status);
        layout->addWidget(&tip);
        setStyleSheet("QWidget{font-size:15px} QPushButton,QLineEdit{padding:10px;border:1px solid #838c9966;border-radius:10px} QPushButton:checked{color:#ff5349}");
        code.setPlaceholderText("Код из игры");code.setMaxLength(5);code.setAlignment(Qt::AlignCenter);
        code.setValidator(new QRegularExpressionValidator(QRegularExpression("[0-9]{5}"),&code));
        layout->addWidget(&code);
        auto *row=new QHBoxLayout;layout->addLayout(row);
        mic.setCheckable(true);sound.setCheckable(true);row->addWidget(&mic);row->addWidget(&sound);
        join.setStyleSheet("background:#007aff;color:white;font-weight:600");layout->addWidget(&join);
        layout->addWidget(&forget);nearby.setWordWrap(true);layout->addWidget(&nearby);layout->addStretch();
        auto *levels=new QHBoxLayout;levels->addWidget(new QLabel("Громкость"));
        volume.setRange(0,100);volume.setValue(QSettings().value("volume",85).toInt());
        levels->addWidget(&volume);layout->addLayout(levels);
        layout->addWidget(new QLabel("voice.hypego.dev   ·   2.0 β1"));
        token=vault("read");updateUi();
        clock.setTimerType(Qt::PreciseTimer);timeout.setSingleShot(true);
        connect(&clock,&QTimer::timeout,this,[this]{play();});
        connect(&timeout,&QTimer::timeout,this,[this]{stop("Сервис не отвечает");});
        connect(&volume,&QSlider::valueChanged,this,[this](int v){QSettings().setValue("volume",v);if(output&&!sound.isChecked())output->setVolume(v/100.);});
        connect(&sound,&QPushButton::clicked,this,[this]{if(output)output->setVolume(sound.isChecked()?0:volume.value()/100.);if(mixer)mixer->clear();updateUi();});
        connect(&mic,&QPushButton::clicked,this,[this]{capture.clear();phase=count=sum=0;updateUi();});
        connect(&forget,&QPushButton::clicked,this,[this]{vault("delete");token.clear();updateUi();});
        connect(&code,&QLineEdit::returnPressed,&join,&QPushButton::click);
        connect(&join,&QPushButton::clicked,this,[this]{
            if(active){stop("Отключено");return;}
            if(token.isEmpty()&&!code.hasAcceptableInput()){status.setText("Введите пять цифр");return;}
            credential=token.isEmpty()?code.text().toLatin1():QByteArray("resume:")+token;
            mixer=std::make_unique<Mixer>();
            active=true;updateUi();
            if(!mixer->ready()){stop("Ошибка аудиокодека");return;}
            QNetworkRequest req(QUrl("wss://voice.hypego.dev/voice"));
            req.setRawHeader("X-HypeVoice-Codec","opus1");
            status.setText("Подключение…");socket.open(req);timeout.start(12000);
        });
        connect(&socket,&QWebSocket::connected,this,[this]{socket.sendTextMessage(QString::fromLatin1(credential));credential.clear();code.clear();});
        connect(&socket,&QWebSocket::textMessageReceived,this,&Chat::roster);
        connect(&socket,&QWebSocket::binaryMessageReceived,this,[this](const QByteArray &packet){
            if(active && !waiting && !sound.isChecked())mixer->receive(packet);
        });
        connect(&socket,&QWebSocket::disconnected,this,[this]{
            if(!active)return;
            int c=socket.closeCode();
            if(c==4004){vault("delete");token.clear();}
            stop(c==4005?"Войдите на сервер и закройте другие сеансы":c==4003||c==4004||c==4007?
                 "Получите новый код через /voice":"Соединение завершено");
        });
    }
    ~Chat() override {stop("Отключено");}
};
int main(int argc,char **argv){
    QApplication app(argc,argv);app.setOrganizationName("HypeGO");app.setApplicationName("HypeVoice");
    Chat chat;chat.show();return app.exec();
}
