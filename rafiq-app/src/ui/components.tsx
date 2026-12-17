import type { ReactNode } from 'react';
import { Pressable, StyleSheet, Text, TextInput, View, type TextInputProps, type TextProps, type ViewStyle } from 'react-native';
import { colors } from './theme.ts';

/** نص عربي محاذى لليمين */
export function T({ style, ...p }: TextProps) {
  return <Text {...p} style={[styles.text, style]} />;
}

export function Card({ title, right, children, style }: { title?: string; right?: ReactNode; children: ReactNode; style?: ViewStyle }) {
  return (
    <View style={[styles.card, style]}>
      {(title || right) && (
        <View style={styles.cardHead}>
          {title ? <T style={styles.cardTitle}>{title}</T> : <View />}
          {right}
        </View>
      )}
      {children}
    </View>
  );
}

type BtnKind = 'primary' | 'secondary' | 'ghost' | 'danger';
export function Btn({ title, onPress, kind = 'primary', disabled, style }: {
  title: string; onPress: () => void; kind?: BtnKind; disabled?: boolean; style?: ViewStyle;
}) {
  return (
    <Pressable
      accessibilityRole="button"
      onPress={onPress}
      disabled={disabled}
      style={({ pressed }) => [styles.btn, btnKinds[kind], disabled && { opacity: 0.5 }, pressed && { opacity: 0.8 }, style]}
    >
      <Text style={[styles.btnText, { color: kind === 'secondary' || kind === 'ghost' ? colors.brand : '#fff' }]}>{title}</Text>
    </Pressable>
  );
}

export function Field({ label, ltr, ...p }: TextInputProps & { label: string; ltr?: boolean }) {
  return (
    <View style={{ flex: 1, minWidth: 140 }}>
      <T style={styles.label}>{label}</T>
      <TextInput
        placeholderTextColor="#9aa7a9"
        {...p}
        style={[styles.input, { textAlign: ltr ? 'left' : 'right', writingDirection: ltr ? 'ltr' : 'rtl' }]}
      />
    </View>
  );
}

export function Pill({ text, tone = 'ok' }: { text: string; tone?: 'ok' | 'off' | 'bad' }) {
  const bg = tone === 'ok' ? colors.brand2 : tone === 'bad' ? colors.dangerSoft : '#eee';
  const fg = tone === 'ok' ? colors.brand : tone === 'bad' ? colors.danger : '#777';
  return (
    <View style={[styles.pill, { backgroundColor: bg }]}>
      <Text style={{ color: fg, fontSize: 13 }}>{text}</Text>
    </View>
  );
}

export const Row = ({ children, style }: { children: ReactNode; style?: ViewStyle }) => (
  <View style={[styles.row, style]}>{children}</View>
);

const btnKinds: Record<BtnKind, ViewStyle> = {
  primary: { backgroundColor: colors.brand },
  secondary: { backgroundColor: colors.brand2 },
  ghost: { backgroundColor: 'transparent', borderWidth: 1, borderColor: colors.brand2 },
  danger: { backgroundColor: colors.danger },
};

export const styles = StyleSheet.create({
  text: { color: colors.ink, textAlign: 'right', writingDirection: 'rtl', fontSize: 15 },
  muted: { color: colors.muted, fontSize: 13 },
  card: {
    backgroundColor: colors.card, borderRadius: 16, padding: 16, marginBottom: 14,
    shadowColor: '#000', shadowOpacity: 0.06, shadowRadius: 4, shadowOffset: { width: 0, height: 1 }, elevation: 1,
  },
  cardHead: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', marginBottom: 10 },
  cardTitle: { fontSize: 17, fontWeight: '700' },
  row: { flexDirection: 'row', flexWrap: 'wrap', gap: 10, alignItems: 'center' },
  btn: { borderRadius: 12, paddingVertical: 12, paddingHorizontal: 16, alignItems: 'center' },
  btnText: { fontWeight: '700', fontSize: 15 },
  label: { color: colors.muted, fontSize: 13, marginBottom: 4 },
  input: {
    borderWidth: 1, borderColor: colors.border, borderRadius: 10, paddingHorizontal: 12, paddingVertical: 10,
    fontSize: 15, color: colors.ink, backgroundColor: '#fff',
  },
  pill: { borderRadius: 999, paddingHorizontal: 10, paddingVertical: 2 },
});
