# Bizon (임시 이름)

B2B 도매 마켓플레이스. 개발 계획과 규칙은 [CLAUDE.md](./CLAUDE.md)를 본다.

## 처음 실행하기

1. **Supabase 프로젝트를 새로 만든다.** 이 앱 전용으로 만들고, 다른 서비스의 프로젝트를 재사용하지 않는다.
2. **DB 만들기.** 둘 중 하나:
   - SQL Editor에 `supabase/migrations/`의 파일 6개를 **파일명 순서대로** 하나씩 붙여 넣고 실행한다.
   - 또는 CLI: `npx supabase link --project-ref <ref>` 후 `npx supabase db push`
     (`supabase/config.toml`이 없다는 오류가 나면 먼저 `npx supabase init`).
3. **환경 변수.** `cp .env.example .env.local` 후 Project Settings > API의 URL과 publishable key를 넣는다.
4. **인증 설정** (Authentication):
   - URL Configuration: Site URL = `http://localhost:3000`, Redirect URLs에 `http://localhost:3000/auth/callback`를 추가한다.
   - Providers > Google: 사용하려면 Google Cloud에서 OAuth 클라이언트를 만들어 ID/Secret을 넣는다. 승인된 리디렉션 URI는 Supabase가 화면에 알려 주는 callback 주소다.
   - 개발 중 이메일 확인 메일이 번거로우면 Providers > Email의 "Confirm email"을 끌 수 있다(운영에서는 켠다).
5. `npm install && npm run dev` 후 http://localhost:3000 을 연다.

## 확인할 것

| 확인 | 기대 결과 |
|---|---|
| `/` 접속 | `/en`으로 이동, 오른쪽 위 언어 선택에서 한국어로 바뀜 |
| 로그인 없이 `/en/home` | 로그인 화면으로 이동 |
| 가입 | (이메일 확인을 켰다면 메일 링크 클릭 후) 업체 정보 입력 화면으로 이동 |
| 업체 정보 4단계 | 단계마다 필수값 검사. 완료하면 홈에서 업체명, 배지, 크레딧 10개가 보임 |
| Supabase > Table Editor | `companies`, `company_members`, `company_contacts`, `company_tags`, `credit_ledger`(+10) 행이 생김 |
| 로그아웃 후 다시 로그인 | 곧바로 홈으로 이동 |

## 검사 명령

```bash
npm run typecheck     # 타입 검사
npm run lint          # 코드 검사
npm run check:i18n    # en.json / ko.json 키 일치 검사
npm run build         # 프로덕션 빌드
supabase/tests/run.sh "postgresql://postgres@localhost:5432"   # 마이그레이션 + RLS 테스트 (버리는 Postgres에서만)
```
