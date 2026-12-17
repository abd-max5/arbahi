import { registerRootComponent } from 'expo';

// يعرّف مهمة الموقع في الخلفية ويشغّل المحرّك حتى لو فتح النظام التطبيق في الخلفية
import * as engine from './src/engine.ts';
import App from './App';

engine.init();
registerRootComponent(App);
