// Please see this file for the latest firebase-js-sdk version:
// https://github.com/firebase/flutterfire/blob/master/packages/firebase_core/firebase_core_web/lib/src/firebase_sdk_version.dart
// 버전은 pubspec.lock의 firebase_core_web가 지원하는 JS SDK 버전(firebase_sdk_version.dart)과 일치시킨다.
importScripts("https://www.gstatic.com/firebasejs/12.15.0/firebase-app-compat.js");
importScripts("https://www.gstatic.com/firebasejs/12.15.0/firebase-messaging-compat.js");

firebase.initializeApp({
    apiKey: "AIzaSyDB-zHTFy8ZAudG-jIMsqv-DYn_cGGCuPE",
    projectId: "karanda-384102",
    messagingSenderId: "859571346515",
    appId: "1:859571346515:web:54c791ab5688ed4a33baa6",
});

const messaging = firebase.messaging();

// ---------------------------------------------------------------------------
// Reporter Hub 백그라운드 알림
//
// 서버는 문구 없이 데이터 메시지만 보낸다. 사용자가 앱에서 설정한 언어로 여기서 문구를 만든다.
// 서비스 워커는 localStorage를 읽지 못하므로 앱이 Cache API에 남긴 로케일을 읽는다
// (lib/utils/report_hub/locale_bridge/report_hub_locale_bridge_web.dart).
// 문구 규칙은 lib/utils/report_hub/report_hub_alert_formatter.dart와 같아야 한다.
// 다른 메시지(뉴스 등 notification 메시지)는 건드리지 않는다 — SDK가 직접 표시한다.
// ---------------------------------------------------------------------------
const REPORT_HUB_TYPE = "REPORT_HUB";
const REPORT_HUB_CACHE = "karanda-report-hub";
const REPORT_HUB_LOCALE_KEY = "/__report-hub/locale";
const REPORT_HUB_TRANSLATION_FILES = { ko: "ko-KR", en: "en-US" };

async function reportHubLocale() {
    try {
        const cache = await caches.open(REPORT_HUB_CACHE);
        const response = await cache.match(REPORT_HUB_LOCALE_KEY);
        if (response) return await response.text();
    } catch (e) {}
    return self.navigator.language || "en-US";
}

async function reportHubTranslations() {
    try {
        const locale = await reportHubLocale();
        const file = REPORT_HUB_TRANSLATION_FILES[locale.split(/[_-]/)[0]] || "en-US";
        const response = await fetch(`/assets/assets/translations/${file}.json`);
        if (response.ok) return await response.json();
    } catch (e) {}
    return {};
}

function reportHubTranslator(translations) {
    return (key) => {
        let node = translations;
        for (const part of key.split(".")) {
            if (node === null || typeof node !== "object") return null;
            node = node[part];
        }
        return typeof node === "string" ? node : null;
    };
}

function reportHubHumanize(value) {
    return value.split("_").filter((part) => part.length > 0)
        .map((part) => part[0].toUpperCase() + part.substring(1)).join(" ");
}

function reportHubTargetName(code, tr) {
    return tr(`reportHub.target.${code}`) || reportHubHumanize(code.toLowerCase());
}

// 채널 코드 `{area}_{nn}`, 채널이 하나뿐인 area는 번호 없이 `{area}` (ReportHubText.channel과 같은 규칙)
function reportHubChannelName(code, tr) {
    const match = /^(.+)_(\d+)$/.exec(code);
    const area = match ? match[1] : code;
    const areaName = tr(`reportHub.channelArea.${area}`) || reportHubHumanize(area);
    return match ? `${areaName} ${parseInt(match[2], 10)}` : areaName;
}

function reportHubTemplateKey(data) {
    if (!data.target) return "serverOpen";
    switch (data.kind) {
        case "SPOTTED": return data.channel ? "spawnedAt" : "spawned";
        case "KILLED": return "killed";
        case "ACTIVATED": return "activated";
        default: return "serverOpen";
    }
}

function reportHubFallback(data) {
    if (!data.target) return "Server is open · {time}";
    switch (data.kind) {
        case "SPOTTED": return "{target} spawned · {channel} · {time}";
        case "KILLED": return "{target} killed · {channel} · {time}";
        case "ACTIVATED": return "{target} active · {channel} · from {time}";
        default: return "Server is open · {time}";
    }
}

function reportHubFormat(data, tr) {
    const title = tr("reportHub.alert.title") || "Reporter Hub";
    const template = tr(`reportHub.alert.${reportHubTemplateKey(data)}`) || reportHubFallback(data);
    const eventAt = new Date(data.eventAt);
    const time = `${String(eventAt.getHours()).padStart(2, "0")}:${String(eventAt.getMinutes()).padStart(2, "0")}`;
    let body = template
        .split("{target}").join(data.target ? reportHubTargetName(data.target, tr) : "")
        .split("{channel}").join(data.channel ? reportHubChannelName(data.channel, tr) : "")
        .split("{time}").join(time);
    if (data.reporterName && data.target) {
        const by = tr("reportHub.alert.by") || "by {reporter}";
        body = `${body} · ${by.split("{reporter}").join(data.reporterName)}`;
    }
    return { title, body };
}

function reportHubRoute(data) {
    if (!data.target || data.kind === "SPOTTED") return "/report-hub";
    const query = new URLSearchParams({ target: data.target });
    if (data.channel) query.set("channel", data.channel);
    return `/report-hub/channels?${query.toString()}`;
}

messaging.onBackgroundMessage(async (message) => {
    const data = message.data || {};
    if (data.type !== REPORT_HUB_TYPE) return;
    // 브라우저는 push마다 알림 표시를 요구한다. 수신자는 서버가 이미 골랐으므로 항상 띄운다.
    const tr = reportHubTranslator(await reportHubTranslations());
    const { title, body } = reportHubFormat(data, tr);
    return self.registration.showNotification(title, {
        body,
        icon: "/icons/android-chrome-512x512.png",
        badge: "/icons/android-chrome-192x192.png",
        tag: data.eventKey,
        data: { reportHubRoute: reportHubRoute(data) },
    });
});

self.addEventListener("notificationclick", (event) => {
    const route = event.notification.data && event.notification.data.reportHubRoute;
    if (!route) return; // Reporter Hub 알림이 아니면 SDK 기본 처리에 맡긴다
    event.notification.close();
    event.waitUntil((async () => {
        const url = new URL(route, self.location.origin).href;
        const windows = await clients.matchAll({ type: "window", includeUncontrolled: true });
        for (const client of windows) {
            if (client.url.startsWith(self.location.origin) && "focus" in client) {
                await client.focus();
                if ("navigate" in client) await client.navigate(url);
                return;
            }
        }
        await clients.openWindow(url);
    })());
});
