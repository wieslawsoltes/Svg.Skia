using System.Text;
using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Syntax;
using Microsoft.CodeAnalysis.Text;

namespace SvgSkiaLean.CodeAnalysis;

/// <summary>Where a block of lines of an original file ended up after a split.</summary>
public sealed record LineMove(string OldFile, int OldStart, int OldEnd, string NewFile, int NewStart);

/// <summary>Result of splitting one file.</summary>
public sealed record SplitResult(string File, IReadOnlyList<string> NewFiles, IReadOnlyList<LineMove> Moves, string? SkippedReason);

/// <summary>
/// Splits large C# files into partial-type part files (<c>Name.PartNN.cs</c>) by moving whole
/// members verbatim; nothing is reformatted or rewritten except adding <c>partial</c> to the type
/// declaration. A cut is only made between members where preprocessor <c>#if</c>/<c>#region</c>
/// nesting is balanced. Every moved line is recorded so proof anchors can be remapped.
/// </summary>
public static class FileSplitter
{
    public static SplitResult Split(string repoRoot, string relativePath, int maxLines, int targetLines, bool write)
    {
        var fullPath = Path.Combine(repoRoot, relativePath);
        var bytes = File.ReadAllBytes(fullPath);
        var hasBom = bytes.Length >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF;
        var text = Encoding.UTF8.GetString(bytes, hasBom ? 3 : 0, bytes.Length - (hasBom ? 3 : 0));
        var newline = text.Contains("\r\n") ? "\r\n" : "\n";
        var source = SourceText.From(text);
        var tree = CSharpSyntaxTree.ParseText(source, MethodInventory.ParseOptions);
        var root = (CompilationUnitSyntax)tree.GetRoot();
        var lineCount = source.Lines.Count;
        if (lineCount <= maxLines)
        {
            return new SplitResult(relativePath, Array.Empty<string>(), Array.Empty<LineMove>(), "small");
        }

        if (root.DescendantTrivia().Any(t => t.IsKind(SyntaxKind.IfDirectiveTrivia)) &&
            root.Members.Any(m => m is NamespaceDeclarationSyntax ns && HasDirective(ns.OpenBraceToken)))
        {
            return new SplitResult(relativePath, Array.Empty<string>(), Array.Empty<LineMove>(), "directive around namespace");
        }

        var types = TopLevelTypes(root).Where(t => LineOf(source, t.Span.End) - LineOf(source, t.SpanStart) + 1 > targetLines).ToList();
        if (types.Count == 0)
        {
            return new SplitResult(relativePath, Array.Empty<string>(), Array.Empty<LineMove>(), "no large type");
        }

        var type = types.OrderByDescending(t => t.Span.Length).First();
        if (type is not ClassDeclarationSyntax and not StructDeclarationSyntax and not RecordDeclarationSyntax)
        {
            return new SplitResult(relativePath, Array.Empty<string>(), Array.Empty<LineMove>(), "unsupported type kind");
        }

        if (HasDirective(type.CloseBraceToken))
        {
            return new SplitResult(relativePath, Array.Empty<string>(), Array.Empty<LineMove>(), "directive before the closing brace");
        }

        var members = type.Members;
        if (members.Count < 2)
        {
            return new SplitResult(relativePath, Array.Empty<string>(), Array.Empty<LineMove>(), "single member");
        }

        // Greedy chunks of consecutive members; cut only where directive nesting is balanced.
        var chunks = new List<List<MemberDeclarationSyntax>> { new() };
        var balance = 0;
        var chunkLines = 0;
        foreach (var member in members)
        {
            var memberLines = LineOf(source, member.FullSpan.End) - LineOf(source, member.FullSpan.Start) + 1;
            if (chunks[^1].Count > 0 && balance == 0 && chunkLines + memberLines > targetLines)
            {
                chunks.Add(new List<MemberDeclarationSyntax>());
                chunkLines = 0;
            }

            chunks[^1].Add(member);
            chunkLines += memberLines;
            balance += DirectiveBalance(member);
        }

        if (chunks.Count < 2 || balance != 0)
        {
            return new SplitResult(relativePath, Array.Empty<string>(), Array.Empty<LineMove>(), "no balanced cut");
        }

        var header = BuildHeader(root, type, source, newline);
        var baseName = Path.GetFileNameWithoutExtension(relativePath);
        var dir = Path.GetDirectoryName(relativePath)!.Replace('\\', '/');
        var newFiles = new List<string>();
        var moves = new List<LineMove>();
        var removed = new List<TextSpan>();
        var part = 1;
        foreach (var chunk in chunks.Skip(1))
        {
            string partFile;
            do
            {
                partFile = $"{dir}/{baseName}.Part{part:00}.cs";
                part++;
            }
            while (File.Exists(Path.Combine(repoRoot, partFile)) && !newFiles.Contains(partFile));

            var span = TextSpan.FromBounds(LineStart(source, chunk[0].FullSpan.Start), chunk[^1].FullSpan.End);
            var body = source.ToString(span);
            if (!body.EndsWith("\n", StringComparison.Ordinal))
            {
                body += newline;
            }

            var content = header.Prefix + body + header.Suffix;
            var oldStart = LineOf(source, span.Start);
            var oldEnd = LineOf(source, span.End - 1);
            var newStart = CountLines(header.Prefix) + 1;
            moves.Add(new LineMove(relativePath, oldStart, oldEnd, partFile, newStart));
            removed.Add(span);
            newFiles.Add(partFile);
            if (write)
            {
                var outBytes = Encoding.UTF8.GetBytes(content);
                File.WriteAllBytes(Path.Combine(repoRoot, partFile), hasBom ? Encoding.UTF8.GetPreamble().Concat(outBytes).ToArray() : outBytes);
            }
        }

        // Remaining text: drop the moved spans and add `partial` to the type declaration if missing.
        var edits = removed.Select(s => new TextChange(s, string.Empty)).ToList();
        if (!type.Modifiers.Any(SyntaxKind.PartialKeyword))
        {
            edits.Add(new TextChange(new TextSpan(KeywordToken(type).SpanStart, 0), "partial "));
        }

        var remaining = source.WithChanges(edits);
        // Map retained lines of the original file to their new line numbers.
        var oldLine = 1;
        var newLine = 1;
        foreach (var span in removed.OrderBy(s => s.Start))
        {
            var cutStart = LineOf(source, span.Start);
            if (cutStart > oldLine)
            {
                moves.Add(new LineMove(relativePath, oldLine, cutStart - 1, relativePath, newLine));
                newLine += cutStart - oldLine;
            }

            oldLine = LineOf(source, span.End - 1) + 1;
        }

        if (oldLine <= lineCount)
        {
            moves.Add(new LineMove(relativePath, oldLine, lineCount, relativePath, newLine));
        }

        if (write)
        {
            var outBytes = Encoding.UTF8.GetBytes(remaining.ToString());
            File.WriteAllBytes(fullPath, hasBom ? Encoding.UTF8.GetPreamble().Concat(outBytes).ToArray() : outBytes);
        }

        return new SplitResult(relativePath, newFiles, moves, null);
    }

    private static IEnumerable<TypeDeclarationSyntax> TopLevelTypes(CompilationUnitSyntax root)
    {
        foreach (var m in root.Members)
        {
            if (m is TypeDeclarationSyntax t)
            {
                yield return t;
            }
            else if (m is BaseNamespaceDeclarationSyntax ns)
            {
                foreach (var t2 in ns.Members.OfType<TypeDeclarationSyntax>())
                {
                    yield return t2;
                }
            }
        }
    }

    private sealed record Header(string Prefix, string Suffix);

    private static Header BuildHeader(CompilationUnitSyntax root, TypeDeclarationSyntax type, SourceText source, string nl)
    {
        var sb = new StringBuilder();
        foreach (var u in root.Usings)
        {
            sb.Append(u.ToString()).Append(nl);
        }

        var suffix = new StringBuilder();
        var ns = type.Parent as BaseNamespaceDeclarationSyntax;
        if (ns is not null)
        {
            if (sb.Length > 0)
            {
                sb.Append(nl);
            }

            if (ns is FileScopedNamespaceDeclarationSyntax)
            {
                sb.Append("namespace ").Append(ns.Name.ToString()).Append(';').Append(nl);
                foreach (var u in ns.Usings)
                {
                    sb.Append(u.ToString()).Append(nl);
                }

                sb.Append(nl);
            }
            else
            {
                sb.Append("namespace ").Append(ns.Name.ToString()).Append(nl).Append('{').Append(nl);
                foreach (var u in ns.Usings)
                {
                    sb.Append(IndentOf(type, source)).Append(u.ToString()).Append(nl);
                }

                suffix.Insert(0, "}" + nl);
            }
        }
        else if (sb.Length > 0)
        {
            sb.Append(nl);
        }

        var indent = IndentOf(type, source);
        var modifiers = type.Modifiers.Select(m => m.Text).ToList();
        if (!modifiers.Contains("partial"))
        {
            modifiers.Add("partial");
        }

        var keyword = KeywordText(type);
        sb.Append(indent).Append(string.Join(" ", modifiers)).Append(' ').Append(keyword).Append(' ')
          .Append(type.Identifier.Text).Append(type.TypeParameterList?.ToString() ?? "").Append(nl)
          .Append(indent).Append('{').Append(nl);
        suffix.Insert(0, indent + "}" + nl);
        return new Header(sb.ToString(), suffix.ToString());
    }

    private static string KeywordText(TypeDeclarationSyntax type) => type switch
    {
        RecordDeclarationSyntax r => r.ClassOrStructKeyword.IsKind(SyntaxKind.StructKeyword) ? "record struct" : "record",
        _ => KeywordToken(type).Text,
    };

    private static SyntaxToken KeywordToken(TypeDeclarationSyntax type) => type.Keyword;

    private static string IndentOf(SyntaxNode node, SourceText source)
    {
        var line = source.Lines.GetLineFromPosition(node.SpanStart);
        var text = line.ToString();
        return text.Substring(0, text.Length - text.TrimStart().Length);
    }

    private static bool HasDirective(SyntaxToken token)
        => token.LeadingTrivia.Any(t => t.IsDirective) || token.TrailingTrivia.Any(t => t.IsDirective);

    private static int DirectiveBalance(SyntaxNode member)
    {
        var balance = 0;
        foreach (var trivia in member.DescendantTrivia(descendIntoTrivia: true).Concat(member.GetLeadingTrivia()).Distinct())
        {
            switch (trivia.Kind())
            {
                case SyntaxKind.IfDirectiveTrivia:
                case SyntaxKind.RegionDirectiveTrivia:
                    balance++;
                    break;
                case SyntaxKind.EndIfDirectiveTrivia:
                case SyntaxKind.EndRegionDirectiveTrivia:
                    balance--;
                    break;
            }
        }

        return balance;
    }

    private static int LineOf(SourceText source, int position)
        => source.Lines.GetLineFromPosition(Math.Min(position, source.Length)).LineNumber + 1;

    private static int LineStart(SourceText source, int position)
        => source.Lines.GetLineFromPosition(position).Start;

    private static int CountLines(string text) => text.Count(c => c == '\n');
}
