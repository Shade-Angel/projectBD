import csv, json, random, uuid, os
from datetime import datetime, timedelta, timezone
rng=random.Random(20261203)
UTC=timezone.utc
NOW=datetime(2026,12,3,12,0,tzinfo=UTC)      # "текущий момент" для данных и запросов
END=datetime(2026,12,2,22,0,tzinfo=UTC)
OUT=os.path.dirname(os.path.abspath(__file__))
def uid(): return str(uuid.UUID(int=rng.getrandbits(128),version=4))
def rdt(a,b): return a+timedelta(seconds=rng.randint(0,max(1,int((b-a).total_seconds()))))
def iso(d): return None if d is None else d.strftime("%Y-%m-%d %H:%M:%S+00")
def write(name,cols,rows):
    with open(f"{OUT}/{name}.csv","w",newline="",encoding="utf-8") as f:
        w=csv.writer(f); w.writerow(cols)
        for r in rows: w.writerow(["" if v is None else (("true" if v else "false") if isinstance(v,bool) else v) for v in r])
# ---------------- users ----------------
male=["ivan","petr","alexey","dmitry","sergey","andrey","nikita","maxim","artem","egor","pavel","denis","kirill","mikhail","oleg","roman","vladimir","timur","ilya","anton"]
female=["anna","maria","elena","olga","natalia","ekaterina","daria","polina","sofia","irina","victoria","alina","yulia","tatiana","ksenia","margarita","vera","lidia","diana","alisa"]
stems=["ivanov","petrov","smirnov","kuznetsov","popov","sokolov","lebedev","morozov","volkov","kozlov","novikov","orlov","belov","grigoriev","titov","zaitsev","pavlov","semenov","golubev","vinogradov","fedorov","medvedev","egorov","kovalev","ilyin"]
used=set(); users=[]
pairs=[("anna","smirnova")]
for _ in range(70):
    f=rng.choice(male+female); s=rng.choice(stems)
    if f in female: s+="a"
    pairs.append((f,s))
for f,s in pairs:
    u=f"{f}_{s}"
    if u in used or len(users)>=60: continue
    used.add(u); users.append((f,s,u))
users=users[:60]
UCR=sorted(rdt(datetime(2025,9,1,tzinfo=UTC),datetime(2026,8,31,tzinfo=UTC)) for _ in users)
UCR[0]=datetime(2025,9,3,9,15,tzinfo=UTC)  # anna_smirnova - один из первых пользователей
doms=["mail.ru","yandex.ru","gmail.com","phystech.edu","outlook.com"]
U=[]
for (f,s,uname),cr in zip(users,UCR):
    st=rng.choices(["online","offline","away","busy"],[18,60,14,8])[0]
    ls=rdt(max(cr,END-timedelta(days=60)),NOW) if rng.random()<0.8 else rdt(cr,NOW-timedelta(days=45))
    if st=="online": ls=NOW-timedelta(minutes=rng.randint(1,20))
    if rng.random()<0.07: ls=None
    ph="$2b$12$"+"".join(rng.choice("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789./") for _ in range(53))
    U.append(dict(id=uid(),username=uname,email=f"{uname}@{rng.choice(doms)}",ph=ph,
        av=(f"https://cdn.example.com/avatars/{uid()}.jpg" if rng.random()<0.65 else None),status=st,ls=ls,cr=cr,up=rdt(cr,NOW)))
for u in U:
    if u["ls"] is not None and u["ls"]<u["cr"]: u["ls"]=u["cr"]
demo=U[0]
write("users",["id","username","email","password_hash","avatar_url","status","last_seen","created_at","updated_at"],
 [[u["id"],u["username"],u["email"],u["ph"],u["av"],u["status"],iso(u["ls"]),iso(u["cr"]),iso(u["up"])] for u in U])
# ---------------- roles / permissions ----------------
base=["owner","admin","moderator","member","guest"]
custom=[]   # справочник из пяти ролей, без дополнительных
R={n:uid() for n in base+custom}
write("chat_role",["id","role_name"],[[i,n] for n,i in R.items()])
PERMS=["mute_member","ban_member","grant_admin"]
perm_rows=[]; role_perms={n:[] for n in R}
for n,ps in [("owner",PERMS),("admin",PERMS),("moderator",["mute_member","ban_member"])]:
    role_perms[n]=list(ps)
for n in custom[:30]:
    role_perms[n]=rng.sample(PERMS,rng.randint(1,3))
for n,ps in role_perms.items():
    for p in ps: perm_rows.append([uid(),R[n],p])
write("permission",["id","role_id","permission_name"],perm_rows)
# ---------------- chats ----------------
groups=[("Группа Б05-401 МФТИ","study"),("Проект по базам данных","study"),("Подготовка к экзамену по матану","study"),("Футбол по субботам","sport"),("Баскетбол во дворе","sport"),("Бег по утрам","sport"),("Рабочий чат: разработка","work"),("Команда фронтенда","work"),("Дежурства и релизы","work"),("Рейд по пятницам","games"),("Турнир по шахматам","games"),("Настолки у Саши","games"),("Семья Ивановых","family"),("Родительский чат","family"),("Дача: планы на лето","family"),("Книжный клуб","books"),("Фантастика и фэнтези","books"),("Поход на Алтай","travel"),("Зимняя поездка в Карелию","travel"),("Репетиции группы","music"),("Гитаристы Москвы","music"),("Кулинарный клуб","cooking"),("Рецепты на каждый день","cooking"),("Соседи по подъезду","family")]
channels=["Новости приложения","Объявления факультета","Афиша мероприятий","Новости клуба настолок","Релизы проекта","Спортивные новости","Книжные новинки","Музыкальный дайджест"]
descs={"study":"Учебный чат группы","sport":"Спортивные встречи и договорённости","work":"Рабочие вопросы команды","games":"Игры и турниры","family":"Семейный чат","books":"Обсуждение книг","travel":"Планирование поездок","music":"Музыкальные репетиции","cooking":"Кулинарные рецепты и советы","news":"Официальные новости и объявления"}
chats=[]
def pick_owner(excl=()):
    return rng.choice([u for u in U if u["id"] not in excl])
for i,(n,th) in enumerate(groups):
    o=demo if i in (0,1,3) else pick_owner()
    cr=rdt(max(o["cr"]+timedelta(days=1),datetime(2025,10,1,tzinfo=UTC)),datetime(2026,9,30,tzinfo=UTC))
    chats.append(dict(id=uid(),type="group",name=n,th=th,desc=descs[th],cr=cr,owner=o))
for n in channels:
    o=pick_owner(); cr=rdt(max(o["cr"]+timedelta(days=1),datetime(2025,10,1,tzinfo=UTC)),datetime(2026,9,30,tzinfo=UTC))
    chats.append(dict(id=uid(),type="channel",name=n,th="news",desc=descs["news"],cr=cr,owner=o))
priv_pairs=set()
for k in range(18):
    while True:
        a=demo if k<3 else rng.choice(U); b=rng.choice(U)
        key=frozenset((a["id"],b["id"]))
        if a is not b and key not in priv_pairs: priv_pairs.add(key); break
    cr=rdt(max(a["cr"],b["cr"])+timedelta(days=1),datetime(2026,10,15,tzinfo=UTC))
    chats.append(dict(id=uid(),type="private",name=None,th="private",desc=None,cr=cr,owner=a,pair=(a,b)))
for c in chats: c["up"]=rdt(c["cr"],NOW)
write("chat",["id","type","name","description","avatar_url","created_at","updated_at"],
 [[c["id"],c["type"],c["name"],c["desc"],(f"https://cdn.example.com/chats/{uid()}.jpg" if c["type"]!="private" and rng.random()<0.6 else None),iso(c["cr"]),iso(c["up"])] for c in chats])
# ---------------- participants ----------------
P=[]; PBY={}   # (chat,user)->dict
def addp(c,u,role,j,left=None):
    p=dict(chat=c,user=u,role=role,j=j,left=left,ne=rng.random()<0.85)
    P.append(p); PBY[(c["id"],u["id"])]=p; c.setdefault("parts",[]).append(p)
for ci,c in enumerate(chats):
    if c["type"]=="private":
        a,b=c["pair"]; addp(c,a,"member",max(c["cr"],a["cr"])); addp(c,b,"member",c["cr"]+timedelta(minutes=rng.randint(1,600)))
        continue
    o=c["owner"]; addp(c,o,"owner",c["cr"])
    size=rng.randint(5,11) if c["type"]=="group" else rng.randint(6,13)
    pool=[u for u in U if u is not o]; rng.shuffle(pool)
    members=pool[:size-1]
    if ci<9 and demo not in members and o is not demo: members[0]=demo
    na=rng.randint(1,2); nm=rng.randint(0,2)
    for k,u in enumerate(members):
        role="member"
        if k<na: role="admin"
        elif k<na+nm: role="moderator"
        elif rng.random()<0.08: role="guest"
        if u is demo and ci in (0,1): role="admin"
        if u is demo and ci in (2,4): role="moderator"
        j=rdt(max(c["cr"],u["cr"])+timedelta(hours=1),min(c["cr"]+timedelta(days=120),END-timedelta(days=2)))
        if j<=c["cr"]: j=c["cr"]+timedelta(hours=1)
        left=None
        if role in("member","guest") and u is not demo and rng.random()<0.13:
            left=rdt(j+timedelta(days=1),END)
        addp(c,u,role,j,left)
write("chat_participant",["chat_id","user_id","role_id","joined_at","left_at","notifications_enabled"],
 [[p["chat"]["id"],p["user"]["id"],R[p["role"]],iso(p["j"]),iso(p["left"]),p["ne"]] for p in P])
def active(p,t): return p["j"]<=t and (p["left"] is None or t<=p["left"])
# ---------------- restrictions ----------------
reasons=["Спам в чате","Оскорбления участников","Флуд","Реклама без согласования","Нарушение правил чата","Многократные оффтоп-сообщения","Ссылки на сторонние ресурсы","Провокации и ругань"]
RS=[]
gchats=[c for c in chats if c["type"]!="private"]
def make_restriction(active_now):
    for _ in range(200):
        c=rng.choice(gchats)
        issuers=[p for p in c["parts"] if p["role"] in("owner","admin","moderator")]
        targets=[p for p in c["parts"] if p["role"] in("member","guest") or p["role"] in custom]
        if not issuers or not targets: continue
        i=rng.choice(issuers); t=rng.choice(targets)
        lo=max(i["j"],t["j"])+timedelta(days=1); hi=min(t["left"] or END,i["left"] or END)
        if active_now:
            lo=max(lo,NOW-timedelta(days=5)); 
        if lo>=hi: continue
        cr=rdt(lo,hi) if not active_now else rdt(lo,min(hi,NOW-timedelta(hours=2)))
        typ="mute" if rng.random()<0.68 else "ban"
        if active_now:
            exp=NOW+timedelta(days=rng.randint(2,20)) if (typ=="mute" or rng.random()<0.5) else None
            rev=None
        else:
            exp=None if (typ=="ban" and rng.random()<0.6) else cr+timedelta(hours=rng.choice([1,3,12,24,72,168,720]))
            rev=None
            if rng.random()<0.2:
                lim=min(exp or NOW,NOW); 
                if lim>cr+timedelta(minutes=5): rev=rdt(cr+timedelta(minutes=5),lim)
        return dict(id=uid(),c=c,i=i,t=t,typ=typ,reason=rng.choice(reasons) if rng.random()<0.9 else None,cr=cr,exp=exp,rev=rev)
for k in range(66):
    r=make_restriction(active_now=(k<14))
    if r: RS.append(r)
write("chat_restriction",["id","chat_id","target_user_id","issued_by_user_id","restriction_type","reason","created_at","expires_at","revoked_at"],
 [[r["id"],r["c"]["id"],r["t"]["user"]["id"],r["i"]["user"]["id"],r["typ"],r["reason"],iso(r["cr"]),iso(r["exp"]),iso(r["rev"])] for r in RS])
def restricted(c,u,t):
    for r in RS:
        if r["c"] is c and r["t"]["user"] is u:
            end=min([x for x in (r["exp"],r["rev"],NOW) if x is not None])
            if r["cr"]<=t<=end: return True
    return False
# ---------------- messages ----------------
common=["Согласен","Да, давайте","Ок","Сейчас посмотрю","Спасибо!","Хорошо, договорились","+1","Не получится, занят","Могу помочь","Напишу позже","Отличная идея","Понял, спасибо","Подожди минуту","Принято"]
pools={
"study":["Кто-нибудь делал домашку по базам данных?","Напоминаю, зачёт в четверг в 10:00","Скиньте конспект лекции, пожалуйста","Я пропустил семинар, что задали?","Дедлайн по проекту продлили до пятницы","Кто идёт в библиотеку после пар?","Преподаватель выложил новые материалы","Не получается запрос с JOIN, поможете?","Сдал лабу, жду проверки","На какое время перенесли консультацию?","Давайте соберёмся и повторим перед экзаменом","Я нашёл хорошее видео по оконным функциям","Аудиторию поменяли, теперь 305","Спасибо за помощь, всё заработало!","Староста, когда выложат расписание?","Завтра пары отменили"],
"sport":["Играем в субботу в 12:00 на поле у школы","Кто берёт мяч?","Я немного опоздаю, начинайте без меня","Отличная игра вчера!","Записываю всех на следующий матч","Нужен ещё один вратарь","Дождь обещают, переносим на воскресенье?","Скиньте деньги за аренду поля","Кто за пиццу после игры?","Форму не забудьте, красные футболки","Травма колена, пропущу пару недель","Предлагаю разделиться на две команды по шесть человек"],
"work":["Релиз переносим на среду","Кто смотрит ревью по задаче?","Созвон через 10 минут","Билд упал, смотрю логи","Закрыл тикет, проверьте","Нужны права на репозиторий","Тестовый стенд снова недоступен","Отправил отчёт заказчику","Демо в пятницу в 15:00","Обновил документацию","Кто на дежурстве в выходные?","Миграцию выкатили без ошибок"],
"games":["Заходите в голосовой через 5 минут","Кто на рейд сегодня вечером?","Новый патч сломал баланс","Выбил редкий предмет!","Собираем пати на подземелье","Сервер лагает, кто ещё?","Турнир в субботу, нужны ещё двое","Скиньте ник для приглашения","GG, отлично сыграли","Обновление скачивается уже час"],
"family":["Не забудьте про воскресный обед","Купите молоко по дороге","Бабушка передаёт привет","Во сколько приедете?","Фото с праздника выложила в альбом","Давайте скинемся на подарок","Как прошёл день?","Позвоните, когда доедете","Билеты на поезд купил","Ужин в семь, не опаздывайте"],
"books":["В этом месяце читаем «Мастера и Маргариту»","Кто уже дочитал первую часть?","Встреча клуба в четверг в кафе","Рекомендую новую книгу по истории","Кому передать мой экземпляр?","Финал оказался неожиданным","Предлагаю выбрать следующую книгу голосованием","Нашёл электронную версию, отправил в файлы"],
"travel":["Билеты на самолёт подорожали","Бронируем жильё на троих?","Маршрут по Карелии готов","Не забудьте паспорта","Погода в горах отличная","Выезжаем в 6 утра","Скиньте фото с вершины","Нашёл хороший хостел недалеко от центра"],
"music":["Репетиция в среду в 19:00","Кто забирает усилитель?","Новая песня получилась, послушайте","Нужен барабанщик на концерт","Скинул аккорды в файлы","Зал забронирован на два часа","Струны порвались, куплю новые"],
"cooking":["Рецепт пирога выложила в файлы","Кто пробовал готовить рамен?","Тесто не поднялось, что делать?","Сегодня запекла курицу с овощами","Подскажите замену сливкам","Получился отличный борщ","Кто идёт на кулинарный мастер-класс?"],
"news":["Вышло обновление приложения: исправлены ошибки","Напоминаем о правилах чата","Завтра плановые технические работы","Опубликовано расписание на неделю","Открыта запись на мероприятие","Итоги недели: что нового","Добавили тёмную тему оформления","Приглашаем на встречу сообщества"],
"private":["Привет! Как дела?","Ты сегодня свободен вечером?","Созвонимся в 19:00?","Скинь адрес, пожалуйста","Я уже выхожу","Ты видел новости?","Спасибо, что помог вчера","Давай встретимся в субботу","Хорошо, буду ждать","Перезвони, когда освободишься","Купи по дороге хлеб, пожалуйста","Я в метро, связь плохая"]}
captions=["Смотрите, что нашёл","Вот фото","Скан документа","Файл с материалами","Презентация к встрече","Архив с примерами",None,None,None]
M=[]; MID={}
for c in chats:
    parts=c["parts"]; start=max(p["j"] for p in parts[:2])+timedelta(minutes=30)
    n={"private":rng.randint(14,26),"group":rng.randint(14,34),"channel":rng.randint(8,15)}[c["type"]]
    if c["type"]!="private" and demo["id"] in [p["user"]["id"] for p in parts]: n+=10
    times=[]
    while len(times)<n:
        span=(END-timedelta(hours=1)-start).total_seconds()
        s=start+timedelta(seconds=span*(rng.random()**0.4))   # смещение к недавним датам
        for _ in range(rng.randint(2,7)):
            times.append(s); s+=timedelta(seconds=rng.randint(20,900))
    times=sorted(t for t in times[:n] if t<=END)
    prev=[]
    for t in times:
        cand=[p for p in parts if active(p,t) and not restricted(c,p["user"],t)]
        if c["type"]=="channel":
            staff=[p for p in cand if p["role"] in("owner","admin")]
            if staff and rng.random()<0.7: cand=staff
        if not cand: continue
        p=rng.choice(cand); typ=rng.choices(["text","image","file","system"],[80,10,8,2])[0]
        if c["type"]=="channel" and p["role"] not in("owner","admin"): typ="text"
        reply=None; content=None
        if typ=="text":
            near=[x for x in prev[-10:] if t-x['cr']<timedelta(hours=8)]
            if near and rng.random()<0.25:
                reply=rng.choice(near); content=rng.choice(common) if rng.random()<0.6 else rng.choice(pools[c["th"]])
            else: content=rng.choice(pools[c["th"]])
        elif typ in("image","file"): content=rng.choice(captions)
        else: content=f"{p['user']['username']} присоединился к чату"
        m=dict(id=uid(),c=c,p=p,typ=typ,content=content,reply=reply,cr=t,deleted=None)
        if typ!="system" and rng.random()<0.035: m["deleted"]=min(NOW,t+timedelta(minutes=rng.randint(2,3000)))
        M.append(m); prev.append(m)
M.sort(key=lambda m:m["cr"])
write("message",["id","chat_id","sender_id","content","message_type","reply_to_message_id","created_at","deleted_at"],
 [[m["id"],m["c"]["id"],m["p"]["user"]["id"],m["content"],m["typ"],(m["reply"]["id"] if m["reply"] else None),iso(m["cr"]),iso(m["deleted"])] for m in M])
# ---------------- read receipts ----------------
MR=[]
for m in M:
    for p in m["c"]["parts"]:
        if p is m["p"] or not active(p,m["cr"]) : continue
        prob=0.45 if p["user"] is demo else rng.choice([0.55,0.7,0.85])
        if m["cr"]>NOW-timedelta(days=2): prob*=0.6
        if rng.random()<prob:
            rt=m["cr"]+timedelta(seconds=rng.randint(10,2*86400))
            if rt<=NOW: MR.append([m["id"],p["user"]["id"],iso(rt)])
write("message_read",["message_id","user_id","read_at"],MR)
# ---------------- edit history ----------------
def degrade(t):
    w=t.split()
    k=rng.random()
    if k<0.4 and len(w)>2: return " ".join(w[:-1])
    if k<0.8:
        i=rng.randrange(len(w)); s=w[i]
        if len(s)>3: s=s[:1]+s[2]+s[1]+s[3:]
        w[i]=s; r=" ".join(w)
        return r if r!=t else t+" "
    return "ну "+t
EH=[]; texts=[m for m in M if m["typ"]=="text" and m["content"] and len(m["content"].split())>2]
for m in rng.sample(texts,70):
    k=rng.choices([1,2,3],[60,28,12])[0]; vs=[m["content"]]
    for _ in range(k):
        v=degrade(vs[-1])
        while v==vs[-1]: v=degrade(v+" ")
        vs.append(v)
    vs=vs[::-1][:-1]   # версии от самой ранней до предпоследней
    t=m["cr"]
    for v in vs:
        t=t+timedelta(minutes=rng.randint(1,600))
        if t>NOW: t=NOW
        EH.append([uid(),m["id"],v,iso(t)])
write("message_edit_history",["id","message_id","old_content","edited_at"],EH)
# ---------------- attachments ----------------
AT=[]
imgs=[("image/jpeg","jpg"),("image/png","png"),("image/webp","webp")]
files=[("application/pdf","pdf"),("application/zip","zip"),("text/plain","txt"),("application/vnd.openxmlformats-officedocument.wordprocessingml.document","docx")]
for m in M:
    if m["typ"]=="image":
        for _ in range(rng.choices([1,2,3,4],[55,25,12,8])[0]):
            ty,ext=rng.choice(imgs); w=rng.choice([800,1080,1280,1920,3024,4000]); h=rng.choice([600,720,1080,1350,2268,3000])
            AT.append([uid(),m["id"],f"https://files.example.com/{uid()}.{ext}",ty,rng.randint(80_000,6_500_000),w,h,iso(m["cr"])])
    elif m["typ"]=="file":
        for _ in range(rng.choices([1,2],[75,25])[0]):
            ty,ext=rng.choice(files)
            AT.append([uid(),m["id"],f"https://files.example.com/{uid()}.{ext}",ty,rng.randint(20_000,12_000_000),None,None,iso(m["cr"])])
write("message_attachment",["id","message_id","file_url","file_type","file_size","width","height","created_at"],AT)
# ---------------- admin actions ----------------
AA=[]
def aa(c,actor,target,typ,det,t): AA.append([uid(),c["id"],actor["user"]["id"],(target["user"]["id"] if target else None),typ,det,iso(t)])
for r in RS:
    aa(r["c"],r["i"],r["t"],r["typ"],f"Причина: {r['reason']}" if r["reason"] else "Без указания причины",r["cr"])
    if r["rev"]: aa(r["c"],r["i"],r["t"],"unmute" if r["typ"]=="mute" else "unban","Ограничение снято досрочно",r["rev"])
for c in gchats:
    owner=next(p for p in c["parts"] if p["role"]=="owner")
    for p in c["parts"]:
        if p["role"] in("admin","moderator"):
            aa(c,owner,p,"grant_role",f"Назначена роль {p['role']}",p["j"]+timedelta(minutes=rng.randint(5,2000)))
    if rng.random()<0.5:
        role=rng.choice(["moderator","admin"]); aa(c,owner,None,"change_permissions",f"Для роли {role} изменён набор прав",rdt(c["cr"]+timedelta(days=2),END))
for m in M:
    if m["deleted"] and m["c"]["type"]!="private" and rng.random()<0.7:
        staff=[p for p in m["c"]["parts"] if p["role"] in("owner","admin","moderator") and p is not m["p"] and active(p,m["deleted"])]
        if staff: aa(m["c"],rng.choice(staff),m["p"],"delete_message",f"Удалено сообщение {m['id']}",m["deleted"])
for p in rng.sample([p for p in P if p["role"] in("admin","moderator") and p["chat"]["type"]!="private"],min(6,1000)):
    owner=next(q for q in p["chat"]["parts"] if q["role"]=="owner")
    t=rdt(p["j"]+timedelta(days=20),END)
    aa(p["chat"],owner,p,"revoke_role","Роль понижена до member",t)
AA.sort(key=lambda r:r[6])
write("chat_admin_action",["id","chat_id","actor_user_id","target_user_id","action_type","details","created_at"],AA)
# ---------------- notifications ----------------
N=[]
def notif(user,typ,title,body,data,t,rid=None):
    read = rng.random()<(0.92 if t<NOW-timedelta(days=3) else 0.35)
    N.append([uid(),user["id"],rid,typ,title,body,json.dumps(data,ensure_ascii=False) if data else None,read,iso(t)])
for u in U: notif(u,"system","Добро пожаловать в Веб-чат!","Ваш аккаунт создан. Присоединяйтесь к чатам и находите друзей.",{"event":"welcome"},u["cr"]+timedelta(seconds=5))
for r in RS:
    word="мут" if r["typ"]=="mute" else "бан"
    until=f" до {r['exp'].strftime('%d.%m.%Y %H:%M')} UTC" if r["exp"] else " бессрочно"
    notif(r["t"]["user"],"restriction",f"Вам выдан {word} в чате «{r['c']['name']}»",f"Ограничение действует{until}."+(f" Причина: {r['reason']}." if r["reason"] else ""),
          {"chat_id":r["c"]["id"],"restriction_type":r["typ"],"expires_at":iso(r["exp"])},r["cr"]+timedelta(seconds=3),r["id"])
for m in rng.sample(M,170):
    if m["typ"]=="system": continue
    rec=[p for p in m["c"]["parts"] if p is not m["p"] and p["ne"] and active(p,m["cr"])]
    if not rec: continue
    p=rng.choice(rec); nm=m["c"]["name"] or "личном чате"
    notif(p["user"],"new_message",f"Новое сообщение от {m['p']['user']['username']}",f"Чат «{nm}»",{"chat_id":m["c"]["id"],"message_id":m["id"]},m["cr"]+timedelta(seconds=2))
for m in rng.sample([m for m in M if m["typ"]=="text" and m["c"]["type"]!="private"],45):
    rec=[p for p in m["c"]["parts"] if p is not m["p"] and active(p,m["cr"])]
    if not rec: continue
    p=rng.choice(rec)
    notif(p["user"],"mention",f"{m['p']['user']['username']} упомянул вас",f"В чате «{m['c']['name']}»",{"chat_id":m["c"]["id"],"message_id":m["id"]},m["cr"]+timedelta(seconds=2))
N.sort(key=lambda r:r[8])
write("notification",["id","user_id","restriction_id","type","title","body","data","is_read","created_at"],N)
# ---------------- user blocks ----------------
UB=set(); rows=[]
popular=rng.sample(U[1:],16)
def addb(a,b):
    if a is b or (a["id"],b["id"]) in UB: return
    UB.add((a["id"],b["id"])); rows.append([a["id"],b["id"],iso(rdt(max(a["cr"],b["cr"])+timedelta(days=1),END))])
for b in popular:
    for a in rng.sample([u for u in U if u is not b],rng.randint(2,3)): addb(a,b)
# заблокированные, которые ещё в общем чате с блокирующим
shared=[(p1["user"],p2["user"]) for c in gchats for p1 in c["parts"] for p2 in c["parts"] if p1 is not p2 and p1["left"] is None and p2["left"] is None]
for a,b in rng.sample(shared,12): addb(a,b)
while len(rows)<60:
    addb(rng.choice(U),rng.choice(U))
write("user_block",["blocker_id","blocked_id","blocked_at"],rows)
print({n:len(open(f"{OUT}/{n}.csv",encoding='utf-8').readlines())-1 for n in ["users","chat","chat_role","permission","chat_participant","chat_restriction","chat_admin_action","notification","message","message_read","message_edit_history","message_attachment","user_block"]})
