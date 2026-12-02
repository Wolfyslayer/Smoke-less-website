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

## Privat APK-distribution via Cloudflare R2

1. Applicera de två beta-migreringarna ovan och därefter
   `202611300001_private_beta_apk.sql` och `202611300002_private_beta_r2.sql`
   i Supabase-projektet `twbwxvtazortlxzxdvtt`. Kör endast migreringar som saknas.
   APK-filen ligger i R2. SQL-migreringarna konfigurerar releaseinformationen
   och behörighetskontrollen.
2. Använd den privata R2-bucketen `smoke-less-beta`. Sätt `R2_ENDPOINT` som
   GitHub Actions-variabel i app-repots miljö `preview` och som Edge Function-secret
   i Supabase. Använd basadressen från R2:s S3 API utan avslutande snedstreck
   eller bucketnamn. I GitHub används `R2_ACCESS_KEY_ID` och `R2_SECRET_ACCESS_KEY`
   för token med läs-/skrivåtkomst. I Supabase använder samma namn lästoken.
3. Skapa en Supabase-access-token för kontot som har åtkomst till projektet
   och lägg den i webb-repots **Settings → Secrets and variables → Actions**
   som `SUPABASE_ACCESS_TOKEN`. Kör **Deploy beta-download to Supabase**
   manuellt från webb-repots `main` i GitHub Actions. Workflödet driftsätter
   enbart `beta-download`. SQL-migreringarna och R2-secrets ställs in separat.

   Funktionen verifierar användarens token via Supabase Auth och kontrollerar
   portalläge, betastatus och aktiv APK innan den signerar en R2-länk i 120 sekunder.
4. Behåll befintliga `SUPABASE_BETA_KEY`, `EXPO_TOKEN`,
   `PREVIEW_GOOGLE_SERVICES_JSON_BASE64` och `PREVIEW_CERTIFICATE_SHA256`
   i GitHub-miljön `preview`. Expo behöver rätt Preview-signering,
   Firebase-konfiguration och ett tillräckligt högt nästa versionCode.
5. När båda PR:arna är mergade, starta **Build private Smoke Less beta** från
   app-repots `main`. Fyll i versionsanteckningar och välj `confirm`. Lämna
   `build_id` tomt för ett nytt bygge eller ange ett befintligt EAS-bygge från
   aktuell fas 32-commit. Workflowet verifierar den signerade APK:n och
   läser tillbaka R2-objektet innan databasen aktiverar versionen.
6. Öppna **Betatestning** i adminpanelen och prova med ett godkänt testkonto.
   Kontrollera också att utloggade, väntande och återkallade konton nekas
   nya länkar och att portalläget Stängd nekar nya länkar.

Det publika webbmanifestet används för GitHub Releases-flödet. Den privata
betan använder signerade länkar till R2.

## Privata skärmbilder för betafeedback

Rapporter och svar ligger i Supabase. Edge Function `beta-feedback-screenshot` kontrollerar det befintliga kontot och rapportens RLS vid varje anrop. Endast en godkänd rapportägare får ladda upp en skärmbild. Rapportägaren med aktuell betaåtkomst och verifierade administratörer får hämta den.

Använd en privat R2-bucket med namnet `smoke-less-feedback`. Håll offentlig bucket-åtkomst avstängd. Funktionen använder befintlig `R2_ENDPOINT` och en separat bucket-begränsad Object Read & Write-nyckel via Supabase-secrets `FEEDBACK_R2_ACCESS_KEY_ID` och `FEEDBACK_R2_SECRET_ACCESS_KEY`. Nyckeln lämnar aldrig servern. Supabase-funktionen skickar filen som en autentiserad nedladdning. Webbplatsen behöver ingen R2 CORS-konfiguration.

1. Efter ägarens godkännande, kontrollera och tillämpa `202611300003_beta_feedback.sql` i det befintliga Supabase-projektet.
2. Efter ägarens godkännande, konfigurera den privata bucketen och dess Supabase-secrets via respektive tjänst.
3. Driftsätt `beta-feedback-screenshot` från den verifierade revisionen före webbplatsens merge. För framtida driftsättningar från `main` finns det manuella GitHub-arbetsflödet `Deploy beta-feedback-screenshot to Supabase`.
4. Verifiera uppladdning och hämtning med en godkänd rapportägare. Verifiera administratörens läsning samt nekad åtkomst för andra testare, återkallade och anonyma användare.
5. Merga webbplats-PR:n efter verifiering. GitHub Pages bygger och publicerar från `main`.

PNG, JPEG och WebP stöds upp till 5 MiB. Varje rapport har en skärmbild på `reports/<report-id>/screenshot`. En upprepad uppladdning bevarar den redan sparade bilden. APK-bucketen och releasekontrollerna används som tidigare.

## Pushnotiser till adminappen

Migration `202612010001_beta_admin_push.sql` kopplar pushenheter till befintliga administratörsroller och köar en leverans per registrerad enhet vid en ny betaansökan eller rapport. Edge Function `beta-admin-push` skickar via Expo och följer upp kvittenser. Den behöver `EXPO_ACCESS_TOKEN` samt `ADMIN_PUSH_WORKER_KEY` i Supabase. Schemalägg ett POST-anrop med bearern hämtad från Vault efter godkänd produktionsmigrering och driftsättning. Androids Expo- och FCM-konfiguration dokumenteras i adminrepots `docs/PUSH_SETUP.md`.

## OTA och versionshistorik

Kör `202612020002_private_beta_ota_changelog.sql` i webbens Supabase-projekt.
Webbplatsens versionshistorik läser de senaste OTA-anteckningarna från
`beta_ota_changelog`. Anteckningarna är offentliga.

Kör **Publish private beta OTA** i app-repot från `main`. Ange
versionsanteckningar. Lämna `publish` av första gången för att jämföra
fas 32-branchens runtime med den aktiva, signerade R2-APK:n utan att
publicera. Om de matchar kan en ny körning med `publish` aktiverad skicka
uppdateringen till Android på EAS-kanalen `preview`. Efter lyckad
publicering registreras anteckningarna i Supabase. Inga nya secrets behövs.

Vid runtime-skillnad krävs en ny privat beta-APK. Om EAS lyckas men
Supabase-inlägget misslyckas är EAS-uppdateringen fortfarande publicerad.
Använd grupp-ID:t i loggen för att verifiera publiceringen innan du
försöker igen.
