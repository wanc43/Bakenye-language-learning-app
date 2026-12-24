class DemoCourse {
  const DemoCourse({
    required this.title,
    required this.level,
    required this.description,
    required this.lessons,
  });

  final String title;
  final String level;
  final String description;
  final List<DemoLesson> lessons;
}

class DemoLesson {
  const DemoLesson({
    required this.title,
    required this.duration,
    required this.summary,
    required this.paragraphs,
    required this.question,
    required this.options,
    required this.correctOption,
    required this.explanation,
  });

  final String title;
  final int duration;
  final String summary;
  final List<String> paragraphs;
  final String question;
  final List<String> options;
  final int correctOption;
  final String explanation;
}

const demoCourses = <DemoCourse>[
  DemoCourse(
    title: 'Getting started with Bakenye',
    level: 'Beginner',
    description: 'A sample course showing how guided learning will work.',
    lessons: [
      DemoLesson(
        title: 'How to use a learning path',
        duration: 4,
        summary: 'Explore lessons, practice and progress.',
        paragraphs: [
          'A learning path groups lessons into a clear sequence. Each lesson introduces one topic, gives you time to review it and ends with a short practice activity.',
          'This sample uses general study skills. It does not teach Lukenye words or claim to represent Bakenye cultural knowledge.',
        ],
        question: 'What is the purpose of a short practice activity?',
        options: [
          'To check what you understood',
          'To replace the lesson',
          'To publish unreviewed information',
          'To skip the learning path',
        ],
        correctOption: 0,
        explanation: 'Practice helps learners check understanding and identify what to review.',
      ),
      DemoLesson(
        title: 'Learning with reliable sources',
        duration: 5,
        summary: 'Understand why sources and review matter.',
        paragraphs: [
          'Good learning material identifies where information came from. A reviewer checks that the content is accurate, understandable and suitable for its audience.',
          'For Lukenye lessons, language examples and meanings must be supplied or confirmed by knowledgeable speakers before they are published as authentic material.',
        ],
        question: 'Who should verify Lukenye vocabulary before publication?',
        options: [
          'An automatic text generator',
          'A knowledgeable Lukenye speaker',
          'A random online word list',
          'An unverified sample lesson',
        ],
        correctOption: 1,
        explanation: 'A knowledgeable speaker must verify language content before it is presented as authentic.',
      ),
    ],
  ),
  DemoCourse(
    title: 'Lukenye learning preparation',
    level: 'Beginner',
    description: 'Prepare to practise vocabulary and conversations with verified materials.',
    lessons: [
      DemoLesson(
        title: 'Practise listening',
        duration: 4,
        summary: 'Use speaker-reviewed recordings when practising pronunciation.',
        paragraphs: [
          'Listen to a reviewed recording, then repeat the word or phrase. Ask a knowledgeable speaker to check your pronunciation.',
          'Do not assume that spelling alone tells you how a word sounds. Use the recording and its source together.',
        ],
        question: 'What should you use to check pronunciation?',
        options: ['A reviewed speaker recording', 'An invented spelling', 'An unrelated language', 'A random guess'],
        correctOption: 0,
        explanation: 'Speaker-reviewed recordings provide a reliable pronunciation reference.',
      ),
      DemoLesson(
        title: 'Build a vocabulary notebook',
        duration: 5,
        summary: 'Record meanings, examples and sources.',
        paragraphs: [
          'For each verified word, record its meaning, an example sentence and the source. Keep any pronunciation guidance alongside it.',
          'Ask a knowledgeable speaker to confirm your notes before sharing them with other learners.',
        ],
        question: 'What belongs in a vocabulary notebook?',
        options: ['Only guesses', 'A verified meaning and source', 'Only a title', 'Unreviewed claims'],
        correctOption: 1,
        explanation: 'A meaning and source make an entry easier to verify and use.',
      ),
    ],
  ),
  DemoCourse(
    title: 'Digital learning essentials',
    level: 'Beginner',
    description: 'A sample course about building a steady learning habit.',
    lessons: [
      DemoLesson(
        title: 'Set a realistic study goal',
        duration: 3,
        summary: 'Break a large goal into manageable steps.',
        paragraphs: [
          'A useful study goal is specific and achievable. Instead of trying to study everything at once, choose a short session and one topic to focus on.',
          'Consistency matters more than completing a very long session once. Review what you learned and decide what to practise next.',
        ],
        question: 'Which is the most manageable study goal?',
        options: [
          'Learn everything today',
          'Study one short topic for ten minutes',
          'Skip review every time',
          'Open many lessons without completing any',
        ],
        correctOption: 1,
        explanation: 'A small, specific goal is easier to complete and repeat.',
      ),
    ],
  ),
];

class DemoArchiveRecord {
  const DemoArchiveRecord({
    required this.category,
    required this.title,
    required this.description,
    required this.note,
  });

  final String category;
  final String title;
  final String description;
  final String note;
}

const demoArchiveRecords = <DemoArchiveRecord>[
  DemoArchiveRecord(
    category: 'Archive guide',
    title: 'How an oral-history record is prepared',
    description: 'A sample workflow for documenting a first-hand account.',
    note: 'A real record should include the contributor’s consent, the date and context of the interview, source attribution, and a review status. This is an example of the archive process, not a Bakenye historical account.',
  ),
  DemoArchiveRecord(
    category: 'Community contribution',
    title: 'A place for community memories',
    description: 'An example of how a personal story could be submitted.',
    note: 'A contributor should decide what may be shared, how they are credited, and whether their recording or name may be published. No personal story is represented in this sample.',
  ),
  DemoArchiveRecord(
    category: 'Language documentation',
    title: 'A verified language entry',
    description: 'A template for recording a word, meaning and pronunciation.',
    note: 'A real entry should be supplied or confirmed by a knowledgeable Lukenye speaker, include pronunciation guidance where available, identify its source, and pass review. This sample deliberately contains no invented Lukenye words.',
  ),
];
