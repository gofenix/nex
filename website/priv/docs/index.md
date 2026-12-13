# Nex Documentation Index

Below is the documentation index for the Nex framework. You can refer to the relevant sections as needed.

The [Nex v0.5.1 Contract](https://github.com/gofenix/nex/blob/main/NEX_CONTRACT.md) defines the framework’s request, response, and routing rules.

Guides marked **Unreleased** describe features available in source only. The `nex_core` 0.5.1 package on Hex does not include them.

## 1️⃣ GETTING STARTED
*   [What is Nex?](/docs/intro) - Framework positioning and core features.
*   [Quick Start](/docs/getting_started) - Run your first app in 5 minutes.
*   [Learning Path](/docs/learning_path) - Onboarding suggestions for different backgrounds.
*   [Vibe Coding Guide](/docs/vibe_coding_guide) - How to let AI write Nex code better for you.

## 2️⃣ TUTORIALS
*   [01. Create First Page](/docs/tutorial_01_first_page) - Basic usage of mount and render.
*   [02. Adding Interaction (Action)](/docs/tutorial_02_actions) - Address Page Actions by their full URLs.
*   [03. Form Handling](/docs/tutorial_03_forms) - Asynchronous forms and file uploads.
*   [04. State Management (Store)](/docs/tutorial_04_state) - Server-side state isolation based on Page ID.
*   [05. Routing System](/docs/tutorial_05_routing) - Deep dive into file system routing.
*   [06. Deployment](/docs/tutorial_06_deployment) - Guide for Docker and cloud platform deployment.

## 3️⃣ CORE CONCEPTS
*   [Rendering Lifecycle](/docs/core_render_guide) - Flow of initial render and asynchronous updates.
*   [Static Rendering](/docs/static_rendering) - Choose SSR, build-time HTML, or incremental regeneration.
*   [Page Actions](/docs/core_action_guide) - Route writes, validate handlers, and show flash messages after redirects.
*   [State Management Depth](/docs/core_state_guide) - Design philosophy of ephemeral state.
*   [Replicated State](/docs/replicated_state) **(Unreleased)** - Set up Mnesia replication with majority checks for page and session state.
*   [Environment Config (Env)](/docs/core_env_guide) - Smart root detection and variable loading.
*   [Declarative Interaction Protocol](/docs/core_htmx_guide) - CSRF protection and Page ID transfer details.
*   [Validation (Validator)](/docs/core_validation_guide) - Parameter validation and type casting.
*   [File Uploads (Upload)](/docs/core_upload_guide) - Securely handling and saving uploaded files.

## 4️⃣ ENHANCED INTERACTIVITY
*   [Alpine.js Integration](/docs/ext_alpine_guide) - Handling client-side local UI logic.
*   [SSE Real-Time Push](/docs/ext_sse_guide) - Zero-conversion Server-Sent Events.
*   [WebSockets & Rate Limiting](/docs/ext_websocket_rate_limit_guide) - Real-time communication and endpoint protection.

## 5️⃣ ADVANCED GUIDES
*   [Building JSON APIs](/docs/adv_api_guide) - Consistent response formats and request handling.
*   [Component-Based Development](/docs/adv_component_guide) - Usage of UI components and slots.

## 6️⃣ ARCHITECTURE
*   [Architecture Overview](/docs/arch_overview) - Request processing flow and design decisions.

## 7️⃣ REFERENCE
*   [Frequently Asked Questions (FAQ)](/docs/reference_faq) - Troubleshoot common development issues.
*   [Release Notes](/docs/release_notes) - Framework version history and feature updates.
