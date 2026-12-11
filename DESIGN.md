# Bagatelle — baby steps towards TUNES

Imagine you're running a long simulation on your x86-64 desktop as part
of a research project. Personal affairs call you away, so you leave the
simulation running. While you're away, someone pulls the plug on your
desktop. No big deal. When the power comes back, the simulation resumes
exactly where it left off. You and the other developers put exactly zero
effort into saving, restoring or checkpointing the simulation.

When you return a few months later, you move the running simulation to
your new AArch64 laptop without interrupting it.

On the laptop, the simulation takes advantage of the latest compiler
optimizations. Perhaps the compiler can now run part of the simulation
on the GPU or NPU, something it couldn't do when you started the experiment.
Meanwhile, the simulation stays connected to the services it was using.
Its cryptographic protocols, graphical user interface and storage backends
have all been upgraded transparently to the running application.

What would it take to make that move? What would the simulation's clients
have to know about it?

We want the clients' existing references to keep designating the same
process. We want to preserve its work, including the effects it has already
had on the world. We also want the freedom to change its implementation
while it runs. Which changes a client can detect depends on what that
client has the authority to observe.

Suppose we interrupt the simulation in the middle of a machine instruction
sequence implementing a procedure call. Where are we in the simulation's
source language? What remains to be done? We may have to let the machine
take more steps before those questions have answers. Can we always
get there without further interaction with the outside world?

For TUNES, we want this [observability](#observation-and-migration) at
every level of the tower, wherever we interrupt the computation.

A debugger can show us the resulting source-level state. A different
implementation of the same language can pick up the computation there.
We might switch from native code to an interpreter to inspect
one iteration, then switch back. We might also put the state away
and resume it later.

**Orthogonal persistence** is one application. As `gerbil-persist` puts it,

> _Orthogonal Persistence_: You bind variable `foo` to 42 at your REPL, but then
> some “youths” steal your laptop while orcs raze your datacenter to the ground.
> So you move to a safer place, get a new laptop, and enter your passphrase in it;
> the system downloads encrypted backups from redundant datacenters on multiple
> other continents; after a few minutes, your interface is restored to the
> same state it was in when you left it, and variable `foo` is still bound to 42.
> Yet not one single instruction in any of your applications ever had
> to even mention anything about storage and retrieval.

What if the orcs arrive while the compiler is compiling itself?
Observability lets us identify the pending work as well as the bindings.
The persistence service must have saved that state somewhere the orcs
couldn't reach, and the new implementation must be able to resume it.

This is a plan for an experiment. [The starting point](#the-starting-point)
describes 0.0.1. The rest describes design constraints, proposed experiments
and [an order in which to try them](#implementation-plan).

## The starting point

[The interpreter](src/010-lambda.scm) accepts S-expressions from Gerbil's
reader. The guest has variables, unary abstraction and unary application.
It evaluates the operator before the operand, by value, with lexical scope.
A closure is the only kind of value.

Consider this [test program](bagatelle-test.ss).

```scheme
((lambda (f) ((lambda (x) (f x)) (lambda (b) b)))
 ((lambda (x) (lambda (y) x)) (lambda (a) a)))
```

At the call `(f x)`, the caller's `x` is the identity closure with parameter
`b`. The `x` captured by `f` is the one with parameter `a`. The machine
must keep track of both. Its continuation is a list of frames with two
constructors.

1. `(Argument operand env)` saves the operand and the caller's environment
   while the operator runs.
2. `(Invoke operator)` holds the resulting closure while the operand runs
   in that caller's environment. Once the operand yields a value, the
   machine pops the frame and enters the body in the closure's environment
   extended with the new binding.

The result is the closure with parameter `a`. A host test can inspect that
parameter. A guest cannot distinguish these two identity functions by
their parameter names. This distinction matters when we change representations.

The CEK machine makes control, environment and continuation explicit.
`step` takes one nonfinal state to another state. `run` returns the final
value. We can keep a state and run it twice because the interpreter leaves
it intact. Gerbil still owns the storage. Nothing survives process exit yet.
There is no guest compiler, parser, object system or persistence service in
0.0.1. See the [README](README.md) for a runnable example.

## Design constraints

### Keep a working system

Start with Gerbil on Gambit, using Gerbil's `v0.19-staging` branch.
[The wrapper](bagatelle.ss) includes numbered Scheme files in an explicit
order. The numbers suggest a reading order. The wrapper specifies the
compilation unit. Use host facilities freely, identify where they enter,
and keep the path from a known seed executable as it evolves.

Use comments for semantic types in portable code. `Symbol Environment → Value`
takes two arguments, `Symbol → Environment → Value` is curried, and
`(Symbol × Environment) → Value` takes one pair. A host structure or macro
is a bootstrap convenience until we give it guest semantics.

### Specify machines functionally

Even an imperative machine can take an explicit store and return a new
store. Model external requests and responses explicitly too. This lets us
instrument a computation before optimizing the whole instrumented program.

Suppose an optimizer proves that each state consumes the only reference to
its predecessor's store. It can overwrite that store. Now add a checkpoint
that retains the predecessor. The argument for destructive update has
ceased to hold. Run the analysis again on the extended machine. A hunk
private to the working generation may still admit in-place updates.

The same issue arises when a debugger retains history or a continuation
can be resumed twice. Record the assumptions behind an optimization so we
can tell when to reconsider it. Internal mutation, caching and physical
sharing are welcome wherever the promised observations permit them.

### Give every intermediate language executable semantics

A language should be a first-class value. Each intermediate language
gets a descriptor through which we can construct, inspect and execute
programs at that level. An interpreter can be inherited or derived by
translation. Keep track of which interpreters are independent enough to
test the translation itself.

An implementation is another first-class value relating two languages
or machines. Start with source, target and translation. Add the relations
between running states, observation procedures, assumptions and evidence
as we exercise them. A sequence of small passes gives us places to stop,
compare executions and replace one pass at a time. We expect a few useful
orders of composition. Changing the order can change the semantics.

### Use the same language on both sides of the bootstrap

Grow the data language, language of programs and metalanguage together.
Gerbil macros can implement the intended surface language until Bagatelle
can process the same sources. No permanent compiler privilege should be
needed to define an extension, run a rewrite strategy, inspect an encoding
or implement a machine. Authority over particular objects remains explicit.

Start with the small functional kernel of
[Pommette](https://github.com/metareflection/poof/blob/main/pommette/pommette.scm).
A mixin takes `super` and then `self`. In curried notation its composition is

```scheme
(def (mix child parent super self)
  (child (parent super self) self))
```

Both increments see the same eventual object. Derive fixed points using
ordinary memoizing laziness. Initially a record can be a function from
symbols to values, with `#f` for a missing key. Clients use record operations
so we can replace that representation. An explicit `#f` masks an inherited
field. A richer protocol could distinguish `(Some #f)` from absence.

Simple mixins require no test of ancestor identity. Multiple inheritance
can wait until we have specified node equality and sharing. This is also
why we distinguish a program DAG node from an occurrence of it in a
particular binding context. For each ornament, such as source locations,
type derivations or instrumentation, say what projecting it away preserves.

## The first language extensions

Autocurrying and single-binding `let` make a useful pair of experiments.
The first extends two existing forms. The second introduces a new one.

```scheme
(lambda (x y) body)  ⇒  (lambda (x) (lambda (y) body))
(f x y)              ⇒  ((f x) y)
(let ((x e)) body)   ⇒  ((lambda (x) body) e)
```

Autocurrying here defines a dialect. When native n-ary calls arrive,
the first application in `((f x) y)` can perform effects before `y` runs.
Keep the two calling conventions distinct. Pommette's selective currying
also gives us a later test of expansion guided by lexical bindings.

Use **mixin inheritance** to assemble a language and **lazy delegation**
to interpret an occurrence through its expansion. Keep the original
`let` available for printing and diagnostics. An operation without a
specialized method can ask the memoized expansion for its answer when the
operation is preserved by that expansion. A whole-program nanopass can use
the same rule to eliminate every `let`.

The benchmark is to add free-variable analysis and `let` independently,
in either order. The inherited analysis should work inside nested forms.
Then implement the direct rule and compare the two answers.

```text
FV(let ((x e)) body) = FV(e) ∪ (FV(body) ∖ {x})
```

In particular, the binder does not scope over its initializer. Later,
a type system with let-polymorphism will require a specialized typing
rule even though the dynamic translation still works.

Give each useful composition a first-class descriptor. A programmer need
only supply the increment. We can defer a general grammar language,
explicit construct descriptors and separate debugging validators until
we have clients for them.

## Keeping a computation alive

### Observation and migration

At an arbitrary reachable interruption point, a concrete machine may be
halfway through implementing an abstract operation. **Observability** at
the chosen layer requires a path using only the specified interaction-free
concrete steps, conventionally called C₀, to a state admitting an abstract
interpretation. Simply waiting for the next I/O operation would fail this
requirement. A useful responsiveness bound is a further obligation.

Establish observability and the corresponding completeness conditions
between adjacent machines so the guarantees compose. Apply PCLSRing at
any user-defined level. An interrupt may find the heap consistent while
an application invariant is temporarily false.

Return to `(f x)`. If we migrate while evaluating the operand, a new
implementation must recover the pending invocation, the captured binding
and the operand's lexical context. Restarting the entire application could
repeat effects. The source of truth includes a back-object recording the
relevant abstraction of the external interaction history.

For a common abstract machine A, first specify a migrator from B to C by
observing B at A and realizing that state in C. Preserve the process's
identity, capabilities and relationships. Then specialize the composition
for the program and two implementations. Deforestation may eliminate the
intermediate state entirely. The same contract covers switching between a
debugger and native code, changing processors and resuming after storage.

### Stopping and suspension

Observation, termination and suspension share the problem of reaching a
suitable boundary. For termination, seek the highest meaningful invariants.
If a stopped computation leaves shared data inconsistent, find the other
processes that depend on those invariants. Isolate the affected state and
repair it, or stop the dependent group together.

Cryogenic suspension preserves the authority to resume the original
processes under their existing identities. A copy for study or a template
for fresh processes must not duplicate that authority. External peers may
have changed or disappeared during suspension. Their protocols determine
what can be restored or must be renegotiated.

Suppose the simulation sends results to a collaborator whose server has
since upgraded its cryptographic protocol. Can the simulation establish
a fresh authenticated connection to the same peer? If it was waiting for
an acknowledgment when suspended, how can it tell which results the peer
already accepted?

### Persistence and memory

Start with whole-machine snapshots. Then implement incremental persistence
over variable-sized hunks. Distinguish pointer-containing and pointer-free
storage, construction, immutable publication and mutable identity. Aim for
immutable data by default. Treat forwarding and retirement as implementation
operations whose effects depend on the layer observing them.

A first write in a new generation can save the previous hunk contents.
Historical references must resolve in the historical view. An immutable
object may refer to a mutable object whose contents differ between views.
Later pack variable-sized hunks into fixed-sized hunks called pages and
apply versioning underneath the allocator. Include allocator metadata in
the snapshot. Test migration in both directions.

Allow a confirmed generation, a frozen transaction awaiting confirmation
and a working generation to coexist. A marker names prior effects. Asking
for progress and waiting for a guarantee are separate operations. A pair
of domain and generation suffices initially if recovery handles reuse,
abandoned intervals and outstanding markers. A later number alone cannot
certify a discarded generation. A domain may forget old evidence under
its retention policy.

Collection, persistence and replication have independent epochs.
Reclaim a representation once all obligations to it have expired or
moved elsewhere. A late message from an old collector must never reclaim
a new occupant of the same storage.

## Implementation plan

Keep each step small enough to leave a runnable system. The order below
is a proposal. Only the first row is complete in 0.0.1.

| Step | What to build | What would demonstrate progress |
| --- | --- | --- |
| 1. Reference machine | Unary CEK with symbol environments | Resume a saved state twice. Run 100,000 steps of self-application with at most one frame. |
| 2. Host embedding | Curried syntax, records, laziness and mixins in Gerbil | Describe the existing machine through a first-class value and run the original tests through it. |
| 3. Language extensions | Autocurrying and `let` | Compose both features, preserve the original forms and compare direct and delegated analyses. |
| 4. First compiler | Named terms → lexical addresses → instruction graphs | Execute at each level. Migrate between CEK and VM mid-application. Compare behavior in contexts that apply the resulting closures. |
| 5. Guest substrate | Booleans, conditionals, interned symbol constants, equality and memoizing promises | Run the same functional record and mixin library in host and guest. Then add checked tagged fixnums. |
| 6. Bytecode | Inheritable instruction and encoding descriptions | Assemble, disassemble and run bytes directly. Compare the graph and bytecode machines at corresponding steps. |
| 7. Stateful guest | Mutation, sequencing, recursive bindings, hunks and bytevectors | Preserve sharing between closures, cyclic data and suspended promises. Build strings over UTF-8 traversal. |
| 8. First persistence | Snapshot explicit machine state at instruction boundaries | For every boundary of a finite computation, restore in a fresh host process and compare with uninterrupted execution. |
| 9. Control and migration | Native n-ary calls, multiple prompts, delimited control and user-defined handlers | Resume an older unary computation under the extended machine. Preserve prompt identity across migration. |
| 10. Durable execution | Atomic checkpoint publication, incremental hunk versions, then overlapping transactions and barriers | Interrupt a checkpoint, recover a committed state and account for abandoned speculative effects. |
| 11. Alternative storage | Version pages below a hunk allocator | Move a suspended computation between both stores and back, preserving aliases and historical views. |

Two demonstrations tie the work together.

- **A running process.** Poll for timer interrupts at basic-block boundaries,
  then allow single-stepping. Synchronize, persist and resume under a second
  implementation. Check a shared mutable binding and prompt identity. Use
  an independent peer's transcript to check that each guest effect occurs
  once in the experiment. Crash recovery across an external effect requires
  a protocol with the peer. A heap snapshot alone cannot guarantee it.
- **A running compiler.** Compose a language, force some lazy properties
  and start compiling. Suspend and resume the compiler. Extend the language
  and reuse artifacts whose dependencies still hold. Check against a clean
  build, including what happens to properties that were never forced.

### Beyond the first demonstrations

Grow towards an R7RS-small variant, then enough of Gambit to host Gerbil.
Inventory actual dependencies as we encounter them. Running a cross-compiled
compiler, having it compile itself and rebuilding it from a small independent
seed are three distinct achievements. A successor to the Gerbil compiler
would be a welcome outcome. Compatibility need not constrain early experiments.

Keep byte production open to inspection and extension through layout,
relocations and encoding. Introduce a native-word machine beneath tagged
values, then target AArch64 Linux and eventually another architecture.
Try specializing an interpreter to a program before pursuing further
Futamura projections. Keep the information needed for observation through
specialization. Explore deriving analyses by abstracting abstract machines,
starting with which handlers can receive an operation.

Interleave hygienic macro expansion and typing. Add phase-relative modules,
runtime metaobjects and user-programmable rewriting with explicit rules
and strategies. Explore Kernel-style operatives where stage boundaries and
authority are clear. Defer writing a reader until the guest has the data
structures to support one.

## Authority, evidence and the bootstrap

Virtualize expansion, module resolution, evaluation and reflection along
with the machine. A program may carry a reference without permission to
inspect it. An operation may require authority from both the object and its
metaobject. Permission to display a value on a particular screen need not
grant permission to send its bytes over the network.

Foreign code must fit the interruption contract. A primitive may return
promptly as one atomic step, implement the VM's continuation protocol, or
communicate by messages from another thread or isolated process. Document
which heap access and callback rights each arrangement requires.

Record a claim with the program or pass it concerns, its context, evidence
and remaining assumptions. An authorized user may supply a proof, require
a runtime check where applicable, trust a specific library claim or accept
weaker guarantees. A child VM may have unrestricted internal axiom authority.
Its parent's confinement argument must remain valid even if the child
assumes falsehood.

Begin formalization in Agda with one multi-step operation and its
observation proof. Seek a common semantic description for the executable
rules, analyses and proofs. Machine-assisted proof search may suggest a
proof, a counterexample or a repair. Distinguish an unchecked assumption,
an inconclusive search and a refuted claim. Report the highest observation
level actually guaranteed.

The bootstrap itself should become a versioned dependency graph. Record
the seed, each step's inputs and outputs, and the authorities and proofs
on which it relies. When splitting, fusing or replacing steps, re-establish
the affected contracts and reuse the other proofs. Keep a clean rebuild
working. Self-compilation alone cannot justify trust in the seed.

## Intellectual starting points

- [Pommette](https://github.com/metareflection/poof/blob/main/pommette/pommette.scm)
  and [Lambda: the Ultimate Object](https://fare.tunes.org/files/cs/poof/ltuo.pdf)
  for functional prototypes and modular extensibility.
- [Nanopass](https://doi.org/10.1145/1016850.1016878),
  [Ziggurat](https://doi.org/10.1017/S0956796808006928) and
  [Turnstile](https://docs.racket-lang.org/turnstile/The_Turnstile_Guide.html)
  for small translations, lazy delegation and typed expansion.
- [Ribbit](https://doi.org/10.1145/3486606.3486783) for the ambition of a
  tiny Scheme VM. We assume no compatibility with its instruction set,
  encoding or uniform three-field representation.
- [PCLSRing](https://fare.tunes.org/tmp/emergent/pclsr.htm),
  [Reflection with First-Class Implementations](https://fare.tunes.org/files/fci2017/fci.pdf)
  and [Climbing Up the Semantic Tower — at Runtime](https://fare.tunes.org/files/climbing/climbing.pdf)
  for interruption, observation and changes of implementation.
