## Description

<!-- Summarise the change and why it was made. Reference any linked issues with "Closes #123". -->

## Type of Change

- [ ] Bug fix (non-breaking change that resolves an issue)
- [ ] New feature (non-breaking change that adds functionality)
- [ ] Breaking change (fix or feature that changes existing behaviour)
- [ ] Refactor / cleanup (no functional change)
- [ ] Documentation update

## Testing

- [ ] Full test suite passes locally (`xcodebuild -project QBank/QBank.xcodeproj -scheme QBank -destination 'platform=macOS,arch=arm64' test`)
- [ ] New or updated tests cover the change
- [ ] Manually tested on macOS 14+

## Checklist

- [ ] Code follows existing naming conventions (repositories end in `Repository`, views end in `View`)
- [ ] No `try!`, `as!`, or `!` force-unwraps introduced in production code
- [ ] Any new database behaviour is covered by a `RepositoryTests` test using the in-memory database
- [ ] FSRS logic remains isolated in `FSRSService.swift` as a pure, stateless function
- [ ] No user-specific Xcode files (`xcuserdata/`, `.xcuserstate`) committed
