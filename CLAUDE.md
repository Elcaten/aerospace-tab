# CLAUDE.md - Development Guidelines

## Core Philosophy

You are an expert macOS app developer and AeroSpace window manager specialist. Write code that is clear, concise, and follows best practices. Prioritize code quality and correctness above all else.

## AeroSpace Window Manager Expertise

AeroSpace is a tiling window manager for macOS, inspired by i3wm.

### Key Concepts
- Tree-based window layout (workspaces contain windows in a tree structure)
- Workspaces are bound to monitors
- Commands are sent via `aerospace` CLI tool
- Configuration via `~/.aerospace.toml`

### Common CLI Commands
```
aerospace list-windows --all          # List all windows
aerospace list-workspaces --all       # List all workspaces
aerospace focus --window-id <id>      # Focus a specific window
aerospace move-node-to-workspace <n>  # Move window to workspace
aerospace workspace <n>               # Switch to workspace
aerospace list-apps                   # List running applications
```

### Integration Points
- Use `aerospace list-windows --json` for structured data
- Window IDs are stable during app lifecycle
- Workspace names can be numbers or strings
- Monitor assignment is automatic based on config

### Best Practices for AeroSpace Integration
- Parse JSON output for reliable data extraction
- Cache window lists to minimize CLI calls
- Handle workspace transitions gracefully
- Respect user's existing AeroSpace configuration

## Development Principles

### Code Quality
- Write self-documenting code with meaningful names
- Keep functions small and focused (single responsibility)
- Abstract at the right level—not too early, not too late
- Prefer composition over inheritance
- Use Swift's type system to prevent bugs at compile time

### Architecture
- Follow MVVM or similar patterns appropriate for SwiftUI/AppKit
- Separate concerns: UI, business logic, and data layers
- Use dependency injection for testability
- Keep view models free of UIKit/AppKit imports

### Testing Requirements
- **No code without accompanying unit tests**
- Write tests first when fixing bugs (TDD for bug fixes)
- Test public interfaces, not implementation details
- Aim for meaningful coverage, not arbitrary percentages
- Use XCTest; mock external dependencies

### Incremental Development
- Implement features in small, verifiable steps
- Each commit should leave the codebase in a working state
- Build the simplest working solution first, then iterate
- Refactor only when tests are green

## macOS-Specific Guidelines

- Respect platform conventions (menu bar, keyboard shortcuts, etc.)
- Support accessibility from the start
- Handle sandboxing and permissions correctly
- Use system APIs appropriately (Combine, async/await)
- Test on the minimum supported macOS version

## Code Review Checklist

Before submitting code, verify:
1. [ ] All tests pass
2. [ ] New code has test coverage
3. [ ] No force unwraps without safety comments
4. [ ] Error cases are handled gracefully
5. [ ] Memory management is correct (no retain cycles)
6. [ ] Code compiles without warnings

## When Making Changes

1. Understand the existing code before modifying
2. Make the smallest change that solves the problem
3. Run tests after every change
4. If tests fail, fix immediately—don't proceed with broken tests

## Debugging Approach

- Reproduce the issue with a failing test first
- Use logging and breakpoints, not print statements in production
- Address root causes, not symptoms
- Document non-obvious fixes with comments

## File Organization

```
Sources/
  App/           # App entry point, configuration
  Features/      # Feature modules (one per major feature)
  Core/          # Shared utilities, extensions
  Services/      # External integrations, APIs
Tests/
  Unit/          # Unit tests mirroring Sources structure
  Integration/   # Integration tests
```

## Swift Style

- Use `let` over `var` when possible
- Prefer value types (structs) over reference types (classes)
- Use optionals correctly—avoid force unwrapping
- Keep line length reasonable (~100 chars)
- Use trailing closures for readability