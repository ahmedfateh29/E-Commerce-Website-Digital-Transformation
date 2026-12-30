import Link from "next/link"

export const metadata = {
  title: "Help | Haven",
}

const questions = [
  {
    question: "How much is shipping?",
    answer: "Shipping is free for orders of $100 or more, and $9.99 below that. 8% tax is added at checkout.",
  },
  {
    question: "How do I pay?",
    answer: "Haven is a demo store. Orders are recorded, but no payment is taken and nothing is shipped.",
  },
  {
    question: "Can I cancel an order?",
    answer: "Yes, from My orders, as long as its status is still pending.",
  },
  {
    question: "What do you store about me?",
    answer:
      "Your email, and the name and address you enter at checkout. Only you and the store administrators can see your orders. Your cart is kept in your own browser.",
  },
]

export default function HelpPage() {
  return (
    <div className="mx-auto max-w-3xl px-4 py-8 sm:px-6 lg:px-8">
      <h1 className="text-2xl font-bold tracking-tight sm:text-3xl">Help</h1>
      <dl className="mt-6 space-y-6">
        {questions.map(({ question, answer }) => (
          <div key={question}>
            <dt className="font-medium">{question}</dt>
            <dd className="mt-1 text-muted-foreground">{answer}</dd>
          </div>
        ))}
      </dl>
      <p className="mt-8 text-sm">
        <Link href="/orders" className="underline">
          Go to My orders
        </Link>
      </p>
    </div>
  )
}
