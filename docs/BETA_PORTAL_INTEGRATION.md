# Smoke Less beta och admin – integrerad webbportal

## Integrering av tidigare PR #23
Funktionerna i den tidigare, separata betaportal-PR:en har lagts på den gemensamma webbplatsen utan att ersätta befintlig startsida, Vape Calculator, molnrecept, eller Smoke Less Preview-kontraktet.

| Funktion i äldre PR | Integrerad lösning |
| --- | --- |
| Egen beta-inloggning/registrering | Samma Supabase-webbkonto via `/account/` eller `/smoke-less/account/` |
| EmailCallback/PasswordReset | Delade säkra verifierings- och återställningssidor `/confirmemail/` och `/recoverpassword/` |
| `/beta/` | `/smoke-less/beta/` (äldre adress omdirigeras) |
| `/admin/` | `/smoke-less/admin/` (äldre adress omdirigeras) |
| Adminstatus och betaansökan | Smoke-specifik kontovy och skyddad adminvy |
| Betaläge och ansökningsstatus | Supabase-tabeller med Row Level Security |
| Release-lås | Server-side trigger bevarad |
| Äldre byggscript och egen authklient | Gemensamt Pages-samlingsbygge och en delad authklient |
| Beta CSS | Isolerat Smoke Less-tema i `src/beta/beta.css` |

## Webbadresser och användarflöden
- `/account/`: Gemensamt konto, ingen Smoke Less-beta-information.
- `/smoke-less/account/`: Samma konto, dessutom betastatus och en **adminlänk endast om rollen har verifierats via Supabase**.
- `/smoke-less/beta/`: Betaansökan och egen status; ingen tillgång ges automatiskt.
- `/smoke-less/admin/`: Skyddad adminpanel. Inloggad icke-admin får nekad åtkomst. RLS och SQL-triggers är den verkliga behörighetsgränsen.
- `/vape-calculator/#/recipes`: Länken till inloggning bär en tillåtelserestrikterad `returnTo`-destination. Lyckad inloggning skickar användaren tillbaka till recepten i stället för projektöversikten.
- Den redan publicerade Android-appen har fortfarande separat Firebase-konto.

## Måste göras i Supabase innan betasidan fungerar
1. Öppna rätt Supabase-projekt med id `twbwxvtazortlxzxdvtt`. Bekräfta att detta är projektet för wolfyslayer.online.
2. Kör `supabase/migrations/202611170001_beta_portal.sql` i SQL Editor **om den inte redan har körts**. Kör därefter `supabase/migrations/202611170002_release_lock.sql`. Dessa migreringar är inte avsedda att köras om utan kontroll.
3. Registrera/verifiera ditt vanliga **webbplatskonto** via `/smoke-less/account/`. I Supabase Authentication → Users, kopiera dess user UUID och lägg till adminrollen *endast via SQL Editor*:

```sql
insert into public.beta_admins(user_id)
values ('DIN_VERIFIERADE_SUPABASE_AUTH_UUID')
on conflict (user_id) do nothing;
```

4. Kontrollera URL Configuration med Site URL `https://wolfyslayer.online`, och tillåt `https://wolfyslayer.online/confirmemail/`, `https://wolfyslayer.online/recoverpassword/`, `https://wolfyslayer.online/account/` och `https://wolfyslayer.online/smoke-less/account/`. Existerande e-postmallar för TokenHash/OTP bör behållas.
5. Om du vill kunna hantera molnrecept krävs också *separata* migrationsfilen `202611190001_private_vape_recipe_bucket.sql` från huvudprojektet. Blanda inte ihop denna privata JSON-bucket med framtida privat APK-lagring.

## Säkerhet och test
- Om SQL eller RLS saknas är beta och admin **stängda**; koden skapar inga nya behörigheter eller publika Storage-policys.
- Testa konton A och B: A som administratör, B som vanlig användare. Bekräfta att B inte kan läsa andra ansökningar, uppdatera godkännanden, ändra portalinställningar eller lägga till sig själv i adminlistan.
- Godkänn B i adminpanelen och kontrollera att den får status `approved` på **Smoke Less-kontot**, men att denna status inte visas på Wolfyslayers övergripande kontosida eller i Vape Calculator.
- Testa att `/admin/` leder vidare till `/smoke-less/admin/`, att icke-admin ser åtkomst nekad, och att inloggning från `/vape-calculator/#/recipes` återgår till recepten.
- Publicering och nedladdning av APK:er är **inte aktiverade**. De kräver senare säker Edge Function, signerad artefakt och fristående releasegrind. Den gamla publik-URL-baserade Preview-funktionen är ännu inte en betaskyddad nedladdning.
- GitHub CI verifierar kod och statiska kontrakt, **inte** live-Supabase-migreringarna eller verklig RLS-isolering.

## Privat APK-distribution

1. Applicera `supabase/migrations/202611300001_private_beta_apk.sql` efter de två
   beta-migreringarna i projektet `twbwxvtazortlxzxdvtt`. Verifiera att
   `smoke-less-beta` visas som privat och att projektets Storage-gräns rymmer
   kandidatens APK. Bucketen använder projektets filstorleksgräns.
2. Publicera Edge Function från webb-repots rot:

   ```sh
   supabase functions deploy beta-download --project-ref twbwxvtazortlxzxdvtt --no-verify-jwt
   ```

   Funktionen verifierar access-token via Supabase Auth vid varje anrop och
   kontrollerar portalläge, godkänt konto och aktiv APK i databasen. Den använder
   Supabase Edge-miljöns inbyggda `SUPABASE_URL` och `SUPABASE_SERVICE_ROLE_KEY`.
3. I app-repots GitHub-miljö `preview`, lägg den serverbaserade Supabase-nyckeln
   (`sb_secret_…`, under Project Settings → API Keys) i `SUPABASE_BETA_KEY`.
   Lägg nyckeln enbart som Actions Secret. Använd befintliga `EXPO_TOKEN` och
   `PREVIEW_GOOGLE_SERVICES_JSON_BASE64` som secrets och
   `PREVIEW_CERTIFICATE_SHA256` som variabel eller secret med Preview-certifikatets
   SHA-256. Expo Preview-projektet måste ha befintlig signering och rätt
   Firebase-konfiguration. Kontrollera att Expos interna bygglänkar kräver
   autentisering och håll artefaktlänkar utanför publika loggar och sidor.
4. När workflowet finns på app-repots `main`, kör **Build private Smoke Less
   beta** från `main`, fyll i release notes och välj `confirm`. Lämna
   `build_id` tomt för att bygga senaste #184-commit, eller återanvänd en färdig
   EAS-build från samma commit. Om en emulator eller testare redan har ett högre
   `versionCode`, synka EAS Preview-räknaren upp till det numret först.
   Det manuella workflowet laddar upp, läser tillbaka och verifierar filen innan
   versionen blir aktiv. Portalläget ändras via adminpanelen.
5. Håll portalen stängd under konfigureringen. Välj sedan **Betatestning** och
   prova med separata testkonton: utloggad, väntande, godkänd och återkallad.
   Godkänd testare ska kunna installera APK:n och uppgradera med data kvar.
   Övriga ska nekas nya länkar. Redan utfärdade länkar kan fungera i högst
   två minuter. Testa också att stängt portalläge nekar nya länkar.

Det publika webbmanifestet används för GitHub Releases-flödet. Den privata
betan använder Storage och delar ut tidsbegränsade länkar via portalen.
