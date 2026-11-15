<p align="center">
  <a href="http://nestjs.com/" target="blank"><img src="https://nestjs.com/img/logo-small.svg" width="120" alt="Nest Logo" /></a>
</p>

[circleci-image]: https://img.shields.io/circleci/build/github/nestjs/nest/master?token=abc123def456
[circleci-url]: https://circleci.com/gh/nestjs/nest

  <p align="center">A progressive <a href="http://nodejs.org" target="_blank">Node.js</a> framework for building efficient and scalable server-side applications.</p>
    <p align="center">
<a href="https://www.npmjs.com/~nestjscore" target="_blank"><img src="https://img.shields.io/npm/v/@nestjs/core.svg" alt="NPM Version" /></a>
<a href="https://www.npmjs.com/~nestjscore" target="_blank"><img src="https://img.shields.io/npm/l/@nestjs/core.svg" alt="Package License" /></a>
<a href="https://www.npmjs.com/~nestjscore" target="_blank"><img src="https://img.shields.io/npm/dm/@nestjs/common.svg" alt="NPM Downloads" /></a>
<a href="https://circleci.com/gh/nestjs/nest" target="_blank"><img src="https://img.shields.io/circleci/build/github/nestjs/nest/master" alt="CircleCI" /></a>
<a href="https://discord.gg/G7Qnnhy" target="_blank"><img src="https://img.shields.io/badge/discord-online-brightgreen.svg" alt="Discord"/></a>
<a href="https://opencollective.com/nest#backer" target="_blank"><img src="https://opencollective.com/nest/backers/badge.svg" alt="Backers on Open Collective" /></a>
<a href="https://opencollective.com/nest#sponsor" target="_blank"><img src="https://opencollective.com/nest/sponsors/badge.svg" alt="Sponsors on Open Collective" /></a>
  <a href="https://paypal.me/kamilmysliwiec" target="_blank"><img src="https://img.shields.io/badge/Donate-PayPal-ff3f59.svg" alt="Donate us"/></a>
    <a href="https://opencollective.com/nest#sponsor"  target="_blank"><img src="https://img.shields.io/badge/Support%20us-Open%20Collective-41B883.svg" alt="Support us"></a>
  <a href="https://twitter.com/nestframework" target="_blank"><img src="https://img.shields.io/twitter/follow/nestframework.svg?style=social&label=Follow" alt="Follow us on Twitter"></a>
</p>
  <!--[![Backers on Open Collective](https://opencollective.com/nest/backers/badge.svg)](https://opencollective.com/nest#backer)
  [![Sponsors on Open Collective](https://opencollective.com/nest/sponsors/badge.svg)](https://opencollective.com/nest#sponsor)-->

## Description

[Nest](https://github.com/nestjs/nest) framework TypeScript starter repository.

## Project setup

```bash
$ npm install
```

## Compile and run the project

```bash
# development
$ npm run start

# watch mode
$ npm run start:dev

# production mode
$ npm run start:prod
```

## Run tests

```bash
# unit tests
$ npm run test

# e2e tests
$ npm run test:e2e

# test coverage
$ npm run test:cov
```

## Deployment

When you're ready to deploy your NestJS application to production, there are some key steps you can take to ensure it runs as efficiently as possible. Check out the [deployment documentation](https://docs.nestjs.com/deployment) for more information.

If you are looking for a cloud-based platform to deploy your NestJS application, check out [Mau](https://mau.nestjs.com), our official platform for deploying NestJS applications on AWS. Mau makes deployment straightforward and fast, requiring just a few simple steps:

```bash
$ npm install -g @nestjs/mau
$ mau deploy
```

With Mau, you can deploy your application in just a few clicks, allowing you to focus on building features rather than managing infrastructure.

## Observability

In production applications, observability is essential for understanding how your system behaves, detecting issues early, and maintaining reliable performance.

[NestJS Observe](https://observe.nestjs.com) automatically instruments your NestJS application, giving you deep visibility into your system with minimal setup:

- **Distributed tracing:** Follow requests across services and understand how they flow through your system.
- **Waterfall analysis:** Visualize request execution and identify slow operations, bottlenecks, and unexpected delays.
- **Performance analysis:** Analyze application performance in real time and quickly pinpoint areas that need optimization.
- **Metrics:** Track key application and infrastructure metrics to understand system health and performance trends.
- **Logging:** Centralize and correlate logs with traces and other telemetry to make debugging easier.
- **Error tracking:** Detect errors quickly and investigate their root causes with the surrounding context.
- **SLA monitoring:** Track service-level objectives and identify when your application is approaching or exceeding defined thresholds.
- **Alarms and alerts:** Set up alerts for critical errors, performance degradation, SLA violations, and other anomalies so your team can react quickly.

This project is already instrumented. Create a free account at [observe.nestjs.com](https://observe.nestjs.com), add an application, and paste the generated app key and secret into the `ObserveModule.forRoot()` call in `src/app.module.ts`.

The free plan needs no payment details and covers 300,000 events a month. You can also browse the [live demo](https://www.observe-demo.nestjs.com/dashboard) first - the whole dashboard over a busy service's data, with nothing to install.

## Employer verification providers

Employer accounts support Company and Individual/Household verification. Employers can publish limited listings before verification; verification integrations remain unavailable until their provider settings are configured.

Configure these environment variables on the backend:

| Variables | Purpose |
| --- | --- |
| `TAX_LOOKUP_URL`, `TAX_LOOKUP_API_KEY` | Company tax registry lookup |
| `OTP_PROVIDER_URL`, `OTP_PROVIDER_API_KEY` | Individual phone OTP |
| `EKYC_PROVIDER_URL`, `EKYC_PROVIDER_API_KEY` | Individual eKYC sessions |

The tax adapter sends a `GET` request to `TAX_LOOKUP_URL?taxCode=<tax-code>` with a Bearer API key. The provider must return JSON in this shape:

```json
{
  "taxCode": "0123456789",
  "companyName": "Example Company",
  "registeredAddress": "Example address",
  "status": "ACTIVE"
}
```

`status` must be `ACTIVE` or `INACTIVE`. The configured provider should verify that the returned tax code exactly matches the requested code.

The OTP adapter sends `POST` requests to `<OTP_PROVIDER_URL>/send` and `/verify`, with a Bearer API key. The send endpoint receives `{ "phone": "...", "purpose": "employer-verification" }` and returns `{ "accepted": true }`; the verify endpoint receives the phone, code, and purpose and returns `{ "verified": true }`.

The eKYC adapter sends `POST <EKYC_PROVIDER_URL>/sessions` with `{ "reference": "<user-id>", "phone": "..." }`. It expects `{ "sessionId": "...", "redirectUrl": "https://..." }`. Status checks use `GET <EKYC_PROVIDER_URL>/sessions/<sessionId>` and expect `{ "status": "PENDING" }`, `"VERIFIED"`, or `"REJECTED"`.

Provider endpoints must use HTTPS except for localhost during development. Do not configure production secrets in source control. When settings are absent, the API reports the integration as unavailable and does not mark the employer verified.

## Employer service commerce

The provider-neutral service-commerce foundation stores configurable VND packages, immutable order/benefit snapshots, payment transaction and webhook-event records, and an auditable employer-entitlement ledger. Admin APIs are protected by the existing `ADMIN` role; employer APIs are scoped to the authenticated employer profile.

The initial release has no configured payment provider. Creating an order only records a `PENDING_PAYMENT` order; it does not create a payment transaction or grant an entitlement. There is no public payment confirmation or webhook endpoint. Entitlements are created only by the internal verified-payment flow after a future provider adapter validates its callback, event identity, amount, and currency. Do not treat a client redirect as payment confirmation.

The optional `PAYMENT_PROVIDER` Nest token is the integration seam for a future adapter. `POST /api/v1/employers/me/service-orders/:id/checkout` returns `503` while no provider is registered; when a provider is registered it must create idempotent checkouts and verify signed callbacks before the internal settlement service is called. No MoMo credentials or adapter are included.

The schema change is in `prisma/migrations/20261113120000_service_commerce_foundation`. The migration has not been applied automatically. Check the target PostgreSQL environment and apply migrations through the normal deployment process before starting the updated backend:

```bash
npx prisma migrate deploy
```

Relevant API routes:

| Role | Route | Purpose |
| --- | --- | --- |
| Employer | `GET /api/v1/employers/me/service-packages` | List active packages for the employer type |
| Employer | `POST /api/v1/employers/me/service-orders` | Create an idempotent order snapshot (no payment attempt) |
| Employer | `POST /api/v1/employers/me/service-orders/:id/checkout` | Start provider checkout; unavailable until an adapter is registered |
| Employer | `GET /api/v1/employers/me/service-orders` | Paginated order history |
| Employer | `GET /api/v1/employers/me/service-transactions` | Paginated transaction history |
| Employer | `GET /api/v1/employers/me/service-entitlements` | Entitlement and ledger history |
| Admin | `GET/POST /api/v1/admin/service-commerce/packages` | List and configure packages/benefits |
| Admin | `GET /api/v1/admin/service-commerce/orders` | Review orders |
| Admin | `GET /api/v1/admin/service-commerce/transactions` | Review transaction history |
| Admin | `GET /api/v1/admin/service-commerce/entitlements` | Review entitlement and ledger history |

`active_job_slots` entitlements increase the existing verification-based active-job cap only when issued from a verified payment. Other entitlement consumption must be called by the corresponding server-side service; there is no client-controlled entitlement grant or spend endpoint.

## Resources

Check out a few resources that may come in handy when working with NestJS:

- Visit the [NestJS Documentation](https://docs.nestjs.com) to learn more about the framework.
- For questions and support, please visit our [Discord channel](https://discord.gg/G7Qnnhy).
- To dive deeper and get more hands-on experience, check out our official video [courses](https://courses.nestjs.com/).
- Deploy your application to AWS with the help of [NestJS Mau](https://mau.nestjs.com) in just a few clicks.
- Auto-instrument your application with [NestJS Observe](https://observe.nestjs.com). Distributed tracing, metrics, and logging made easy. Error tracking and performance monitoring for your NestJS applications.
- Visualize your application graph and interact with the NestJS application in real-time using [NestJS Devtools](https://devtools.nestjs.com).
- Need help with your project (part-time to full-time)? Check out our official [enterprise support](https://enterprise.nestjs.com).
- To stay in the loop and get updates, follow us on [X](https://x.com/nestframework) and [LinkedIn](https://linkedin.com/company/nestjs).
- Looking for a job, or have a job to offer? Check out our official [Jobs board](https://jobs.nestjs.com).

## Support

Nest is an MIT-licensed open source project. It can grow thanks to the sponsors and support by the amazing backers. If you'd like to join them, please [read more here](https://docs.nestjs.com/support).

## Stay in touch

- Author - [Kamil Myśliwiec](https://twitter.com/kammysliwiec)
- Website - [https://nestjs.com](https://nestjs.com/)
- Twitter - [@nestframework](https://twitter.com/nestframework)

## License

Nest is [MIT licensed](https://github.com/nestjs/nest/blob/master/LICENSE).
