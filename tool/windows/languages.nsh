; Each row requires both file descriptions and the complete set of messages.
!macro Language nlf PortableDescription SetupDescription RequiresX64 \
    InstallPrompt MainComponent DesktopShortcut UninstallPrompt \
    SetupBusy InvalidFolder UnsafeFolder SetupLocked SetupFailed ShortcutFailed \
    UninstallUnsafe UninstallLocked UninstallFailed
  LoadLanguageFile "${NSISDIR}\Contrib\Language files\${nlf}.nlf"
  !insertmacro VersionInfo ${LANG_${nlf}} "${${KIND}Description}"
  LangString RequiresX64 ${LANG_${nlf}} "${RequiresX64}"
  !if "${KIND}" == "Setup"
    LangString InstallPrompt ${LANG_${nlf}} "${InstallPrompt}"
    LangString MainComponent ${LANG_${nlf}} "${MainComponent}"
    LangString DesktopShortcut ${LANG_${nlf}} "${DesktopShortcut}"
    LangString UninstallPrompt ${LANG_${nlf}} "${UninstallPrompt}"
    LangString SetupBusy ${LANG_${nlf}} "${SetupBusy}"
    LangString InvalidFolder ${LANG_${nlf}} "${InvalidFolder}"
    LangString UnsafeFolder ${LANG_${nlf}} "${UnsafeFolder}"
    LangString SetupLocked ${LANG_${nlf}} "${SetupLocked}"
    LangString SetupFailed ${LANG_${nlf}} "${SetupFailed}"
    LangString ShortcutFailed ${LANG_${nlf}} "${ShortcutFailed}"
    LangString UninstallUnsafe ${LANG_${nlf}} "${UninstallUnsafe}"
    LangString UninstallLocked ${LANG_${nlf}} "${UninstallLocked}"
    LangString UninstallFailed ${LANG_${nlf}} "${UninstallFailed}"
  !endif
!macroend

; NSIS selects the Windows UI language and falls back to the first table.
!insertmacro Language English "Klangtix Portable" "Klangtix Setup" \
  "Klangtix requires 64-bit Windows." \
  "Install Klangtix ${VERSION} for your account in $INSTDIR." \
  "Klangtix and Start menu shortcut" \
  "Desktop shortcut" \
  "Remove Klangtix from your account? Other files in the installation folder will be kept." \
  "Klangtix setup is already running." \
  "Cannot verify the Klangtix installation folder for this account." \
  "The install folder is in use, redirected, or belongs to a different installation. Uninstall any previous version first." \
  "Close Klangtix and retry setup." \
  "Unable to complete setup. Check free space and your account permissions." \
  "Klangtix was installed but the desktop shortcut could not be created." \
  "Cannot verify this Klangtix installation. No files were removed." \
  "Close Klangtix and retry uninstall." \
  "Unable to remove the Klangtix uninstall registration."

!insertmacro Language German "Klangtix (portable Version)" "Klangtix-Installationsprogramm" \
  "Klangtix benötigt eine 64-Bit-Version von Windows." \
  "Klangtix ${VERSION} wird nur für Ihr Benutzerkonto installiert.$\r$\n$INSTDIR" \
  "Klangtix und Verknüpfung im Startmenü" \
  "Desktopverknüpfung" \
  "Möchten Sie Klangtix für Ihr Benutzerkonto deinstallieren? Andere Dateien im Installationsordner bleiben erhalten." \
  "Das Installationsprogramm von Klangtix wird bereits ausgeführt." \
  "Der Klangtix-Installationsordner für dieses Benutzerkonto konnte nicht überprüft werden." \
  "Der Installationsordner wird bereits verwendet, ist umgeleitet oder gehört zu einer anderen Installation. Deinstallieren Sie zuerst die bisherige Version." \
  "Schließen Sie Klangtix und starten Sie die Installation erneut." \
  "Die Installation konnte nicht abgeschlossen werden. Prüfen Sie den freien Speicherplatz und die Berechtigungen Ihres Benutzerkontos." \
  "Klangtix wurde installiert. Die Desktopverknüpfung konnte jedoch nicht erstellt werden." \
  "Diese Klangtix-Installation konnte nicht überprüft werden. Es wurden keine Dateien gelöscht." \
  "Schließen Sie Klangtix und starten Sie die Deinstallation erneut." \
  "Der Registrierungseintrag für die Deinstallation von Klangtix konnte nicht entfernt werden."

!insertmacro Language SimpChinese "Klangtix 便携版" "Klangtix 安装程序" \
  "Klangtix 需要 64 位 Windows 系统。" \
  "Klangtix ${VERSION} 将仅为当前用户安装到以下目录。$\r$\n$INSTDIR" \
  "Klangtix 和“开始”菜单快捷方式" \
  "桌面快捷方式" \
  "确定要为当前用户卸载 Klangtix 吗？安装目录中的其他文件将保留。" \
  "Klangtix 安装程序已在运行。" \
  "无法验证当前用户的 Klangtix 安装目录。" \
  "安装目录已被占用、已重定向或属于其他安装实例。如果已安装旧版 Klangtix，请先将其卸载。" \
  "请关闭 Klangtix，然后重新安装。" \
  "无法完成安装。请检查可用磁盘空间和当前用户的权限。" \
  "Klangtix 已安装，但无法创建桌面快捷方式。" \
  "无法验证 Klangtix 的安装信息。未删除任何文件。" \
  "请关闭 Klangtix，然后重试卸载。" \
  "无法从注册表中删除 Klangtix 的卸载信息。"

!insertmacro Language TradChinese "Klangtix 可攜版" "Klangtix 安裝程式" \
  "Klangtix 需要 64 位元版的 Windows。" \
  "Klangtix ${VERSION} 將僅為目前的使用者安裝到下列資料夾。$\r$\n$INSTDIR" \
  "Klangtix 和「開始」功能表捷徑" \
  "桌面捷徑" \
  "確定要為目前的使用者解除安裝 Klangtix 嗎？安裝資料夾中的其他檔案將會保留。" \
  "Klangtix 安裝程式已在執行中。" \
  "無法驗證目前使用者的 Klangtix 安裝資料夾。" \
  "安裝資料夾使用中、已重新導向或屬於其他安裝項目。若已安裝舊版 Klangtix，請先解除安裝。" \
  "請關閉 Klangtix，然後重試安裝。" \
  "無法完成安裝。請檢查可用磁碟空間和目前使用者的權限。" \
  "Klangtix 已安裝，但無法建立桌面捷徑。" \
  "無法驗證此 Klangtix 安裝項目。未刪除任何檔案。" \
  "請關閉 Klangtix，然後重試解除安裝。" \
  "無法從登錄中移除 Klangtix 的解除安裝資訊。"

!insertmacro Language Japanese "Klangtix ポータブル版" "Klangtix インストーラー" \
  "Klangtix には 64 ビット版の Windows が必要です。" \
  "Klangtix ${VERSION} を現在のユーザー専用にインストールします。$\r$\n$INSTDIR" \
  "Klangtix とスタート メニューのショートカット" \
  "デスクトップのショートカット" \
  "現在のアカウントから Klangtix をアンインストールしますか？インストールフォルダー内の他のファイルは残ります。" \
  "Klangtix のインストーラーは既に実行中です。" \
  "現在のユーザーの Klangtix インストールフォルダーを確認できません。" \
  "インストールフォルダーは使用中か、リダイレクトされているか、別のインストールに使用されています。以前のバージョンがある場合は、先にアンインストールしてください。" \
  "Klangtix を閉じてから、もう一度インストールしてください。" \
  "インストールを完了できません。ディスクの空き容量と現在のユーザーのアクセス許可を確認してください。" \
  "Klangtix はインストールされましたが、デスクトップにショートカットを作成できませんでした。" \
  "Klangtix のインストール情報を確認できません。ファイルは削除されていません。" \
  "Klangtix を閉じてから、もう一度アンインストールしてください。" \
  "レジストリから Klangtix のアンインストール情報を削除できません。"

!insertmacro Language Korean "Klangtix 포터블 버전" "Klangtix 설치 프로그램" \
  "Klangtix를 사용하려면 64비트 Windows가 필요합니다." \
  "Klangtix ${VERSION} 버전을 현재 사용자 계정에만 설치합니다.$\r$\n$INSTDIR" \
  "Klangtix 및 시작 메뉴 바로 가기" \
  "바탕 화면 바로 가기" \
  "현재 사용자 계정에서 Klangtix를 제거하시겠습니까? 설치 폴더의 다른 파일은 그대로 유지됩니다." \
  "Klangtix 설치 프로그램이 이미 실행 중입니다." \
  "현재 사용자 계정의 Klangtix 설치 폴더를 확인할 수 없습니다." \
  "설치 폴더가 사용 중이거나 리디렉션되었거나 다른 설치에 속해 있습니다. 이전 버전이 설치되어 있으면 먼저 제거하세요." \
  "Klangtix를 닫고 설치를 다시 시도하세요." \
  "설치를 완료할 수 없습니다. 디스크 여유 공간과 현재 사용자 계정의 권한을 확인하세요." \
  "Klangtix를 설치했지만 바탕 화면에 바로 가기를 만들 수 없습니다." \
  "Klangtix 설치 정보를 확인할 수 없습니다. 파일을 삭제하지 않았습니다." \
  "Klangtix를 닫고 제거를 다시 시도하세요." \
  "레지스트리에서 Klangtix 제거 정보를 삭제할 수 없습니다."

!insertmacro Language French "Klangtix (version portable)" "Programme d’installation de Klangtix" \
  "Klangtix nécessite une version 64 bits de Windows." \
  "Klangtix ${VERSION} sera installé uniquement pour votre compte.$\r$\n$INSTDIR" \
  "Klangtix et raccourci dans le menu Démarrer" \
  "Raccourci sur le Bureau" \
  "Désinstaller Klangtix de votre compte ? Les autres fichiers du dossier d’installation seront conservés." \
  "Le programme d’installation de Klangtix est déjà en cours d’exécution." \
  "Impossible de vérifier le dossier d’installation de Klangtix pour ce compte." \
  "Le dossier d’installation est utilisé, redirigé ou associé à une autre installation. Désinstallez d’abord toute version antérieure." \
  "Fermez Klangtix et relancez l’installation." \
  "Impossible de terminer l’installation. Vérifiez l’espace disque disponible et les autorisations de votre compte." \
  "Klangtix a été installé, mais le raccourci sur le Bureau n’a pas pu être créé." \
  "Impossible de vérifier cette installation de Klangtix. Aucun fichier n’a été supprimé." \
  "Fermez Klangtix et relancez la désinstallation." \
  "Impossible de supprimer l’entrée de désinstallation de Klangtix dans le Registre."

!insertmacro Language SpanishInternational "Klangtix (versión portátil)" "Instalador de Klangtix" \
  "Klangtix requiere una versión de Windows de 64 bits." \
  "Klangtix ${VERSION} se instalará solo para su cuenta.$\r$\n$INSTDIR" \
  "Klangtix y acceso directo en el menú Inicio" \
  "Acceso directo en el escritorio" \
  "¿Desea desinstalar Klangtix de su cuenta? Se conservarán los demás archivos de la carpeta de instalación." \
  "El instalador de Klangtix ya está en ejecución." \
  "No se puede verificar la carpeta de instalación de Klangtix para esta cuenta." \
  "La carpeta de instalación está en uso, está redirigida o pertenece a otra instalación. Desinstale primero cualquier versión anterior." \
  "Cierre Klangtix y vuelva a intentar la instalación." \
  "No se pudo completar la instalación. Compruebe el espacio libre en el disco y los permisos de su cuenta." \
  "Klangtix se instaló, pero no se pudo crear el acceso directo en el escritorio." \
  "No se puede verificar esta instalación de Klangtix. No se eliminó ningún archivo." \
  "Cierre Klangtix y vuelva a intentar la desinstalación." \
  "No se pudo eliminar del Registro la entrada de desinstalación de Klangtix."

!insertmacro Language PortugueseBR "Klangtix (versão portátil)" "Instalador do Klangtix" \
  "O Klangtix requer uma versão de 64 bits do Windows." \
  "O Klangtix ${VERSION} será instalado somente para a sua conta.$\r$\n$INSTDIR" \
  "Klangtix e atalho no menu Iniciar" \
  "Atalho na área de trabalho" \
  "Deseja desinstalar o Klangtix da sua conta? Os outros arquivos da pasta de instalação serão mantidos." \
  "O instalador do Klangtix já está em execução." \
  "Não é possível verificar a pasta de instalação do Klangtix para esta conta." \
  "A pasta de instalação está em uso, foi redirecionada ou pertence a outra instalação. Desinstale primeiro qualquer versão anterior." \
  "Feche o Klangtix e tente instalar novamente." \
  "Não foi possível concluir a instalação. Verifique o espaço livre em disco e as permissões da sua conta." \
  "O Klangtix foi instalado, mas não foi possível criar o atalho na área de trabalho." \
  "Não foi possível verificar esta instalação do Klangtix. Nenhum arquivo foi excluído." \
  "Feche o Klangtix e tente desinstalar novamente." \
  "Não foi possível remover do Registro a entrada de desinstalação do Klangtix."

!insertmacro Language Russian "Портативная версия Klangtix" "Программа установки Klangtix" \
  "Для работы Klangtix требуется 64-разрядная версия Windows." \
  "Klangtix ${VERSION} будет установлен только для вашей учётной записи.$\r$\n$INSTDIR" \
  "Klangtix и ярлык в меню «Пуск»" \
  "Ярлык на рабочем столе" \
  "Удалить Klangtix из вашей учётной записи? Остальные файлы в папке установки будут сохранены." \
  "Программа установки Klangtix уже запущена." \
  "Не удалось проверить папку установки Klangtix для этой учётной записи." \
  "Папка установки занята, перенаправлена или относится к другой установке. Если установлена предыдущая версия, сначала удалите её." \
  "Закройте Klangtix и повторите попытку установки." \
  "Не удалось завершить установку. Проверьте свободное место на диске и права вашей учётной записи." \
  "Приложение Klangtix установлено, но создать ярлык на рабочем столе не удалось." \
  "Не удалось проверить данные об установке Klangtix. Ни один файл не был удалён." \
  "Закройте Klangtix и повторите попытку удаления." \
  "Не удалось удалить из реестра запись об удалении Klangtix."

; Arabic.nlf sets RTL. Isolate the version and the Windows path as left-to-right text.
!insertmacro Language Arabic "النسخة المحمولة من Klangtix" "برنامج تثبيت Klangtix" \
  "يتطلب Klangtix إصدار 64 بت من Windows." \
  "سيتم تثبيت ${U+2066}Klangtix ${VERSION}${U+2069} لحسابك فقط.$\r$\n${U+2066}$INSTDIR${U+2069}" \
  "تطبيق Klangtix واختصار في قائمة «ابدأ»" \
  "اختصار على سطح المكتب" \
  "هل تريد إزالة Klangtix من حسابك؟ سيتم الاحتفاظ بالملفات الأخرى في مجلد التثبيت." \
  "برنامج تثبيت Klangtix قيد التشغيل بالفعل." \
  "تعذر التحقق من مجلد تثبيت Klangtix لهذا الحساب." \
  "مجلد التثبيت قيد الاستخدام أو تمت إعادة توجيهه أو يخص تثبيتًا آخر. أزل أي إصدار سابق أولًا." \
  "أغلق Klangtix ثم أعد محاولة التثبيت." \
  "تعذر إكمال التثبيت. تحقق من المساحة المتوفرة على القرص وأذونات حسابك." \
  "تم تثبيت Klangtix، لكن تعذر إنشاء اختصار على سطح المكتب." \
  "تعذر التحقق من بيانات تثبيت Klangtix. لم يتم حذف أي ملفات." \
  "أغلق Klangtix ثم أعد محاولة الإزالة." \
  "تعذر حذف إدخال إزالة Klangtix من سجل Windows."

!insertmacro Language Italian "Klangtix (versione portatile)" "Programma di installazione di Klangtix" \
  "Klangtix richiede una versione di Windows a 64 bit." \
  "Klangtix ${VERSION} verrà installato solo per il tuo account.$\r$\n$INSTDIR" \
  "Klangtix e collegamento nel menu Start" \
  "Collegamento sul desktop" \
  "Disinstallare Klangtix dal tuo account? Gli altri file nella cartella di installazione verranno conservati." \
  "Il programma di installazione di Klangtix è già in esecuzione." \
  "Impossibile verificare la cartella di installazione di Klangtix per questo account." \
  "La cartella di installazione è in uso, è reindirizzata o appartiene a un’altra installazione. Disinstalla prima eventuali versioni precedenti." \
  "Chiudi Klangtix e riprova a installarlo." \
  "Impossibile completare l’installazione. Controlla lo spazio disponibile su disco e le autorizzazioni del tuo account." \
  "Klangtix è stato installato, ma non è stato possibile creare il collegamento sul desktop." \
  "Impossibile verificare questa installazione di Klangtix. Nessun file è stato eliminato." \
  "Chiudi Klangtix e riprova a disinstallarlo." \
  "Impossibile rimuovere dal registro di sistema la voce di disinstallazione di Klangtix."
