import { useEffect, useState } from 'react';
import { ActivityIndicator, Linking, Modal, Pressable, StyleSheet, Text, View } from 'react-native';
import { whatsappLink } from '../core/message.ts';
import * as engine from '../engine.ts';
import { colors } from './theme.ts';

export function AlertOverlay({ s }: { s: engine.EngineState }) {
  const alert = s.alert;
  const [now, setNow] = useState(Date.now());

  useEffect(() => {
    if (alert?.phase !== 'countdown') return;
    const t = setInterval(() => setNow(Date.now()), 250);
    return () => clearInterval(t);
  }, [alert?.phase]);

  if (!alert) return null;
  const left = Math.max(0, Math.ceil((alert.deadline - now) / 1000));
  const ambulance = s.country?.ambulance ?? '112';

  return (
    <Modal visible animationType="fade" transparent={false} onRequestClose={() => {}}>
      <View style={st.wrap}>
        <Text style={st.title}>⚠️ {alert.reason}</Text>

        {alert.phase === 'countdown' && (
          <>
            <Text style={st.count}>{left}</Text>
            <Text style={st.sub}>سيتم إرسال موقعك ونبضك لأهلك</Text>
            <Big title="✅ أنا بخير — ألغِ التنبيه" onPress={engine.imFine} light />
            <Big title="🆘 أرسل الآن" onPress={engine.sendNow} />
          </>
        )}

        {alert.phase === 'sending' && (
          <>
            <ActivityIndicator size="large" color="#fff" style={{ marginVertical: 24 }} />
            <Text style={st.sub}>جاري تحديد موقعك وإرسال التنبيه…</Text>
          </>
        )}

        {alert.phase === 'sent' && alert.message && (
          <>
            <Text style={[st.sub, { marginVertical: 16 }]}>
              {alert.autoSent ? '✅ تم إرسال التنبيه لأهلك تلقائياً. أكّد عبر واتساب:' : 'اضغط لإرسال التنبيه لأهلك فوراً:'}
            </Text>
            {s.settings.contacts.map((c) => (
              <Big key={c.phone} title={`💬 واتساب إلى ${c.name}`} onPress={() => Linking.openURL(whatsappLink(c.phone, alert.message!))} />
            ))}
            <Big title="✉️ رسالة SMS للجميع" onPress={() => engine.openSms()} />
            <Big title={`🚑 اتصل بالإسعاف (${ambulance})`} onPress={() => Linking.openURL('tel:' + ambulance)} />
            <Big title="إغلاق" onPress={engine.closeAlert} outline />
          </>
        )}
      </View>
    </Modal>
  );
}

function Big({ title, onPress, light, outline }: { title: string; onPress: () => void; light?: boolean; outline?: boolean }) {
  return (
    <Pressable
      accessibilityRole="button"
      onPress={onPress}
      style={({ pressed }) => [
        st.big,
        light && { backgroundColor: colors.brand2 },
        outline && { backgroundColor: 'transparent', borderWidth: 1, borderColor: '#fff' },
        pressed && { opacity: 0.8 },
      ]}
    >
      <Text style={[st.bigText, light && { color: colors.brand }]}>{title}</Text>
    </Pressable>
  );
}

const st = StyleSheet.create({
  wrap: { flex: 1, backgroundColor: '#8e1f12', alignItems: 'center', justifyContent: 'center', padding: 24 },
  title: { color: '#fff', fontSize: 22, fontWeight: '700', textAlign: 'center', writingDirection: 'rtl' },
  count: { color: '#fff', fontSize: 96, fontWeight: '800', marginVertical: 8 },
  sub: { color: '#fff', fontSize: 16, textAlign: 'center', writingDirection: 'rtl', marginBottom: 8 },
  big: { backgroundColor: 'rgba(255,255,255,0.18)', borderRadius: 14, paddingVertical: 16, paddingHorizontal: 18, marginTop: 10, minWidth: 280, alignItems: 'center' },
  bigText: { color: '#fff', fontSize: 18, fontWeight: '700' },
});
