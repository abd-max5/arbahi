import { useEffect, useState, useSyncExternalStore } from 'react';
import { Alert, Linking, ScrollView, Share, StyleSheet, Text, View } from 'react-native';
import { StatusBar } from 'expo-status-bar';
import { SafeAreaProvider, SafeAreaView } from 'react-native-safe-area-context';
import { emergencyNumbers } from './src/core/gulf.ts';
import { normalizePhone } from './src/core/message.ts';
import * as engine from './src/engine.ts';
import { familyLink } from './src/services/server.ts';
import { AlertOverlay } from './src/ui/AlertOverlay.tsx';
import { Btn, Card, Field, Pill, Row, T, styles as ui } from './src/ui/components.tsx';
import { colors } from './src/ui/theme.ts';

const BAND_LABEL: Record<engine.EngineState['band'], string> = {
  off: 'السوارة غير متصلة',
  scanning: 'نبحث عن السوارة…',
  connecting: 'جاري الاتصال…',
  connected: 'متصلة',
  reconnecting: 'انقطع الاتصال… نعيد الربط',
  sim: 'وضع التجربة',
};

export default function App() {
  const s = useSyncExternalStore(engine.subscribe, engine.getState);
  useEffect(() => { engine.init(); }, []);

  return (
    <SafeAreaProvider>
      <StatusBar style="light" />
      <SafeAreaView edges={['top']} style={{ flex: 1, backgroundColor: colors.brand }}>
        <View style={{ flex: 1, backgroundColor: colors.bg, direction: 'rtl' }}>
          <ScrollView contentContainerStyle={{ paddingBottom: 40 }}>
            <View style={st.header}>
              <Text style={st.h1}>⌚ رفيق السفر</Text>
              <Text style={st.hsub}>مرافقك في سفراتك بدول الخليج: السوارة تراقب نبضك، والتطبيق يحدد موقعك ويطمّن أهلك.</Text>
            </View>
            <View style={{ paddingHorizontal: 12, marginTop: -12 }}>
              {s.ready ? <Home s={s} /> : null}
            </View>
          </ScrollView>
        </View>
      </SafeAreaView>
      <AlertOverlay s={s} />
    </SafeAreaProvider>
  );
}

function Home({ s }: { s: engine.EngineState }) {
  const active = !!s.trip?.active;
  const link = familyLink(s.trip);

  const onSos = () => {
    if (!engine.sos()) Alert.alert('رفيق السفر', 'أضف جهة اتصال من أهلك أولاً.');
  };

  const onTrip = async () => {
    if (active) {
      Alert.alert('إنهاء الرحلة', 'إيقاف المراقبة وتتبع الموقع؟', [
        { text: 'إلغاء', style: 'cancel' },
        { text: 'إنهاء', style: 'destructive', onPress: () => engine.stopTrip() },
      ]);
      return;
    }
    const err = await engine.startTrip();
    if (err) Alert.alert('رفيق السفر', err);
  };

  const onShare = () => {
    if (link) Share.share({ message: `أنا مسافر وهذا رابط متابعة موقعي ونبضي مباشرة عبر رفيق السفر:\n${link}` });
  };

  return (
    <>
      {/* الحالة الآن */}
      <Card title="الحالة الآن" right={<Pill text={active ? 'المراقبة فعّالة' : 'الرحلة متوقفة'} tone={active ? 'ok' : 'off'} />}>
        <Row style={{ flexWrap: 'nowrap' }}>
          <View style={[st.vital, s.abnormal && { backgroundColor: colors.dangerSoft }]}>
            <Text style={[st.big, s.abnormal && { color: colors.danger }]}>❤️ {s.bpm ?? '--'}</Text>
            <T style={[ui.muted, st.center]}>نبضة/دقيقة</T>
            <T style={[ui.muted, st.center]}>{BAND_LABEL[s.band]}{s.bandName ? `: ${s.bandName}` : ''}</T>
          </View>
          <View style={st.vital}>
            <Text style={st.big}>{s.country?.flag ?? (s.pos ? '🌍' : '📍')}</Text>
            <T style={st.center}>{s.country?.name ?? (s.pos ? 'خارج دول الخليج' : 'الموقع غير محدد')}</T>
            <T style={[ui.muted, st.center]}>
              {s.pos ? `${s.pos.lat.toFixed(4)}, ${s.pos.lng.toFixed(4)}` : '—'}
            </T>
          </View>
        </Row>
        {active && s.tracking === 'foreground' && (
          <T style={[ui.muted, { marginTop: 8, color: colors.danger }]}>
            ⚠️ الموقع يعمل والتطبيق مفتوح فقط. اسمح بالموقع «دائماً» من إعدادات الجوال لتعمل المراقبة والجوال مقفل.
          </T>
        )}
      </Card>

      <Btn title="🆘 طوارئ — أرسل لأهلي الآن" kind="danger" onPress={onSos} style={st.sos} />

      {/* أرقام الطوارئ */}
      <Card title={`أرقام الطوارئ في ${s.country?.name ?? 'دول الخليج'}`} style={{ marginTop: 14 }}>
        <Row>
          {emergencyNumbers(s.country).map((e) => (
            <Btn key={e.number} title={`${e.label}: ${e.number}`} kind="ghost" onPress={() => Linking.openURL('tel:' + e.number)} style={{ flexGrow: 1 }} />
          ))}
        </Row>
      </Card>

      {/* السوارة */}
      <Card title="السوارة">
        <T style={[ui.muted, { marginBottom: 10 }]}>
          يدعم أي سوارة أو ساعة أو حزام صدر يبث النبض عبر البلوتوث (Heart Rate Service). خلّ السوارة قريبة ومشغّلة.
        </T>
        <Row>
          {s.band === 'off' || s.band === 'sim' ? (
            <Btn title="ربط السوارة" onPress={engine.connectBand} />
          ) : (
            <Btn title="فصل السوارة" kind="secondary" onPress={engine.disconnectBand} />
          )}
          <Btn title={s.sim ? 'إيقاف المحاكاة' : 'وضع التجربة (محاكاة)'} kind="ghost" onPress={s.sim ? engine.stopSim : engine.startSim} />
        </Row>
        {s.sim && (
          <Row style={{ marginTop: 10 }}>
            {([['normal', 'نبض طبيعي'], ['high', 'نبض مرتفع'], ['low', 'نبض منخفض'], ['lost', 'نزع السوارة']] as const).map(([m, label]) => (
              <Btn key={m} title={label} kind={s.sim === m ? 'secondary' : 'ghost'} onPress={() => engine.setSimMode(m)} />
            ))}
          </Row>
        )}
      </Card>

      {/* الرحلة */}
      <Card title="الرحلة">
        <Row>
          <Btn title={active ? '⏹ أنهِ الرحلة' : '▶️ ابدأ الرحلة'} onPress={onTrip} />
          <Btn title="شارك رابط المتابعة مع الأهل" kind="secondary" onPress={onShare} disabled={!active || !link} />
        </Row>
        <T style={[ui.muted, { marginTop: 8 }]}>
          {active
            ? link
              ? 'شارك رابط المتابعة مع أهلك ليشوفوا موقعك ونبضك مباشرة.'
              : 'المراقبة فعّالة. عند أي تنبيه يجهّز التطبيق رسالة واتساب/SMS لأهلك.'
            : 'عند بدء الرحلة يبدأ تتبع الموقع ومراقبة النبض حتى والجوال في جيبك.'}
        </T>
      </Card>

      <SettingsCard s={s} />

      <Card title="السجل">
        {s.log.length === 0 ? <T style={ui.muted}>لا يوجد شيء بعد.</T> : null}
        {s.log.slice(0, 30).map((l, i) => (
          <T key={l.t + ':' + i} style={ui.muted}>
            {new Date(l.t).toLocaleTimeString('ar-SA')} — {l.msg}
          </T>
        ))}
      </Card>
    </>
  );
}

function SettingsCard({ s }: { s: engine.EngineState }) {
  const [cName, setCName] = useState('');
  const [cPhone, setCPhone] = useState('');
  const set = s.settings;

  const add = () => {
    const phone = normalizePhone(cPhone);
    if (!cName.trim() || !phone) {
      Alert.alert('رفيق السفر', 'اكتب الاسم ورقم الجوال مع رمز الدولة، مثال: +966512345678');
      return;
    }
    engine.addContact({ name: cName.trim(), phone });
    setCName('');
    setCPhone('');
  };

  const num = (v: string, fallback: number) => {
    const n = parseInt(v, 10);
    return Number.isFinite(n) && n > 0 ? n : fallback;
  };

  return (
    <Card title="بياناتي وأهلي">
      <Row>
        <Field label="اسمي" defaultValue={set.name} placeholder="مثال: عبدالله" onEndEditing={(e) => engine.updateSettings({ name: e.nativeEvent.text.trim() })} />
        <Field label="العمر" defaultValue={set.age} keyboardType="number-pad" placeholder="40" onEndEditing={(e) => engine.updateSettings({ age: e.nativeEvent.text.trim() })} />
      </Row>
      <View style={{ marginTop: 10 }}>
        <Field label="ملاحظات صحية (أمراض، أدوية، فصيلة الدم)" defaultValue={set.medical} placeholder="مثال: سكري، فصيلة الدم O+" onEndEditing={(e) => engine.updateSettings({ medical: e.nativeEvent.text.trim() })} />
      </View>

      <T style={[ui.cardTitle, { marginTop: 18, marginBottom: 6 }]}>جهات الاتصال (الأهل)</T>
      {set.contacts.length === 0 && <T style={ui.muted}>لم تُضف أحداً بعد. أضف على الأقل شخصاً واحداً من أهلك.</T>}
      {set.contacts.map((c, i) => (
        <View key={c.phone + i} style={st.contact}>
          <T>
            <Text style={{ fontWeight: '700' }}>{c.name}</Text>  <Text style={ui.muted}>{c.phone}</Text>
          </T>
          <Btn title="حذف" kind="ghost" onPress={() => engine.removeContact(i)} style={{ paddingVertical: 6 }} />
        </View>
      ))}
      <Row style={{ marginTop: 8 }}>
        <Field label="الاسم" value={cName} onChangeText={setCName} placeholder="أم محمد" />
        <Field label="الجوال مع رمز الدولة" value={cPhone} onChangeText={setCPhone} placeholder="+9665XXXXXXXX" keyboardType="phone-pad" ltr />
      </Row>
      <Btn title="+ إضافة" kind="secondary" onPress={add} style={{ marginTop: 8 }} />

      <T style={[ui.cardTitle, { marginTop: 18, marginBottom: 6 }]}>حدود النبض</T>
      <Row>
        <Field label="تنبيه إذا زاد عن" defaultValue={String(set.hrHigh)} keyboardType="number-pad" onEndEditing={(e) => engine.updateSettings({ hrHigh: num(e.nativeEvent.text, 140) })} />
        <Field label="تنبيه إذا قل عن" defaultValue={String(set.hrLow)} keyboardType="number-pad" onEndEditing={(e) => engine.updateSettings({ hrLow: num(e.nativeEvent.text, 45) })} />
      </Row>
      <T style={[ui.muted, { marginTop: 8 }]}>
        لازم يستمر النبض غير الطبيعي 20 ثانية قبل التنبيه. وإذا انقطعت قراءة السوارة دقيقتين أثناء الرحلة يُعتبر تنبيه. بعدها عندك 15 ثانية تضغط «أنا بخير» قبل ما يُرسل لأهلك.
      </T>

      <T style={[ui.cardTitle, { marginTop: 18, marginBottom: 6 }]}>خادم المتابعة (اختياري)</T>
      <Field
        label="عنوان الخادم لرابط متابعة الأهل والإرسال التلقائي"
        defaultValue={set.serverUrl}
        placeholder="https://…supabase.co/functions/v1/rafiq"
        autoCapitalize="none"
        autoCorrect={false}
        keyboardType="url"
        ltr
        onEndEditing={(e) => engine.updateSettings({ serverUrl: e.nativeEvent.text.trim() })}
      />
    </Card>
  );
}

const st = StyleSheet.create({
  header: { backgroundColor: colors.brand, paddingHorizontal: 16, paddingTop: 12, paddingBottom: 26 },
  h1: { color: '#fff', fontSize: 24, fontWeight: '800', textAlign: 'right', writingDirection: 'rtl' },
  hsub: { color: '#e3f1ee', fontSize: 14, marginTop: 4, textAlign: 'right', writingDirection: 'rtl' },
  vital: { flex: 1, backgroundColor: '#f7faf9', borderRadius: 14, paddingVertical: 14, paddingHorizontal: 8, alignItems: 'center' },
  big: { fontSize: 34, fontWeight: '800', color: colors.ink },
  center: { textAlign: 'center' },
  sos: { paddingVertical: 22, borderRadius: 20, borderBottomWidth: 5, borderBottomColor: colors.dangerDark },
  contact: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', paddingVertical: 6, borderBottomWidth: 1, borderBottomColor: '#eef2f1' },
});
