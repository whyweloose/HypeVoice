#pragma once
#include <QByteArray>
#if defined(Q_OS_MACOS)
#include <Security/Security.h>
#elif defined(Q_OS_WIN)
#include <windows.h>
#include <wincred.h>
#else
#include <QProcess>
#endif

// Only store the pairing token in a platform credential store.
inline QByteArray vault(const char *action,QByteArray token={}){
    const bool read=!qstrcmp(action,"read"),save=!qstrcmp(action,"save");
    QByteArray result;
#if defined(Q_OS_MACOS)
    const QByteArray service="dev.hypego.voice.qt",account="player";
    UInt32 size=0;void *bytes=nullptr;SecKeychainItemRef item=nullptr;
    auto status=SecKeychainFindGenericPassword(nullptr,service.size(),service.data(),account.size(),
                                              account.data(),&size,&bytes,&item);
    if(status==errSecSuccess){
        if(read)result=QByteArray(static_cast<char*>(bytes),int(size));
        else if(save)status=SecKeychainItemModifyAttributesAndData(item,nullptr,token.size(),token.data());
        else status=SecKeychainItemDelete(item);
        SecKeychainItemFreeContent(nullptr,bytes);CFRelease(item);
    }else if(save && status==errSecItemNotFound){
        status=SecKeychainAddGenericPassword(nullptr,service.size(),service.data(),account.size(),account.data(),
                                             token.size(),token.data(),nullptr);
    }
    if(save && status==errSecSuccess)result=token;
#elif defined(Q_OS_WIN)
    wchar_t target[]=L"HypeVoice/voice.hypego.dev";
    PCREDENTIALW item=nullptr;
    if(read){
        if(CredReadW(target,CRED_TYPE_GENERIC,0,&item)){
            result=QByteArray(reinterpret_cast<char*>(item->CredentialBlob),item->CredentialBlobSize);
            CredFree(item);
        }
    }else if(save){
        CREDENTIALW cred{};
        cred.Type=CRED_TYPE_GENERIC;cred.TargetName=target;cred.Persist=CRED_PERSIST_LOCAL_MACHINE;
        cred.CredentialBlobSize=token.size();cred.CredentialBlob=reinterpret_cast<LPBYTE>(token.data());
        if(CredWriteW(&cred,0))result=token;
    }else CredDeleteW(target,CRED_TYPE_GENERIC,0);
#else
    QProcess process;
    QStringList args{read?"lookup":save?"store":"clear"};
    if(save)args<<"--label=HypeVoice";
    args<<"application"<<"dev.hypego.voice.qt";
    process.start("secret-tool",args);
    if(!process.waitForStarted(1000))return {};
    if(save)process.write(token);
    process.closeWriteChannel();
    if(process.waitForFinished(3000)&&process.exitCode()==0)
        result=save?token:process.readAllStandardOutput().trimmed();
#endif
    return result;
}
